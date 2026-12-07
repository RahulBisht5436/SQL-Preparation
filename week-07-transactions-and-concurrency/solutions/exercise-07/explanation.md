# Exercise 7 - A checkout that cannot oversell: explanation

## 7.1 and 7.2: the batch version of allocation

`SUM(quantity) OVER (PARTITION BY product_id ORDER BY order_date, order_id)` is a running total of the
demand for each product, oldest order first. A line can be fulfilled when the running total, including
itself, fits in the stock. `order_id` breaks ties between orders placed at the same moment, so the
allocation is deterministic: two runs never disagree about who was "first".

7.2 rolls the lines up with `bool_and`: an order ships complete only if every line can be fulfilled.
Order 26 cannot, because *The Pragmatic Programmer* has no stock. One simplification is worth saying out
loud in a design review: a line of an order that cannot ship complete still counts towards the running
demand, so it "reserves" stock that a later order could have used. Whether that is right is a business
decision (do you hold stock for a partially available order, or release it?), not a SQL one.

This batch query is how a nightly allocation job works. The online checkout below makes the same
decision one order at a time, at the moment of purchase, which is where concurrency bites.

## 7.3: what makes the checkout correct

### It cannot oversell

The stock is reserved by one statement, `UPDATE ... SET stock_qty = stock_qty - :qty WHERE stock_qty >= :qty`.
The check and the decrement happen under the row lock, and a waiting buyer re-checks against the latest
committed stock (Exercise 4.6). There is no window between "is there stock?" and "take it". The stress
test proves it: 100 requests for 10 machines produced exactly 10 orders and left the stock at 0, never
below.

### It is atomic

The stock change, the order, the outbox event and the stored response are all written in one
transaction (a function call is one statement, so it runs inside one). If anything fails, nothing is
kept: there is never an order without an event, an event without an order, or stock taken without an
order.

### It is idempotent

Networks fail in the worst place: the server commits the order, and the response is lost on the way
back. The client cannot tell that apart from a request that never arrived, so it retries. Without
protection, the retry places a second order. The **idempotency key**, generated once by the client
for the *intent* ("this checkout"), and sent with every retry, makes the retry harmless:

1. The first call inserts the key, does the work, and stores the response next to the key, all in the
   same transaction.
2. A later call with the same key hits the primary key conflict (`ON CONFLICT DO NOTHING` inserts 0
   rows) and returns the stored response, marked `"replayed": true`.
3. A **concurrent** duplicate (the retry arrives while the first call is still running) is handled by
   the same primary key: the second `INSERT` waits for the first transaction to finish, then sees the
   conflict and reads the now-committed response. No locks were written by hand for this.
4. The same key with **different** arguments is a client bug, so it is rejected (`22023`) rather than
   silently answered with someone else's result. Stripe's API behaves the same way.

The stress test drew keys from only 30 values, so most keys arrived several times, often at the same
moment. Every key got exactly one response and at most one order.

A rejected request (`out_of_stock`) is stored and replayed too: the same request gets the same answer.
A shopper who tries again tomorrow is making a new request and must get a new key. Keys also need an
expiry policy (Stripe keeps them 24 hours): a nightly job can delete old rows from
`checkout_requests` once their orders no longer need them.

### It is safe to call

`SET search_path = pg_catalog, pg_temp` on the function, together with schema-qualified names, means a
caller cannot change what `txn.products` resolves to by creating objects in their own schema. That
matters most for `SECURITY DEFINER` functions (Week 08), and it is a good habit everywhere.

## 7.5: the outbox relay and "at least once"

The checkout writes the `order.placed` event to `txn.outbox` instead of calling the email or payment
service directly. A relay process then publishes unpublished events:

1. In a short transaction, select up to 100 unpublished events `FOR UPDATE SKIP LOCKED`. A second
   relay running at the same time skips them and takes the next batch.
2. Publish them to the broker and wait for its acknowledgement.
3. Mark them published and commit.

If the relay crashes between steps 2 and 3, the transaction rolls back, the events stay unpublished, and
the next pass publishes them again. Publishing can therefore happen more than once, never zero times:
**at least once**. Marking them first and publishing after the commit would flip that to *at most once*,
losing events on a crash, which is worse for anything involving money. Consumers deduplicate on
`event_id` with their own idempotency table, giving exactly-once *effects*.

The alternative to polling is change data capture: Debezium reads the outbox inserts from PostgreSQL's
write-ahead log through logical decoding and publishes them, with no polling queries (Week 08).

## 7.6: why not call the payment provider inside the transaction, or use two-phase commit?

**Inside the transaction**, the payment call would hold the stock row lock for the duration of a network
call to a third party (hundreds of milliseconds, or 30 seconds on a bad day), so every other buyer of
that product would queue behind it. Worse, the two systems can still disagree. If the payment succeeds
and then the database commit fails (or the connection drops), the customer is charged with no order. If
the call times out, you do not know whether it succeeded. No local transaction can include a remote
side effect.

**Two-phase commit** (XA, `PREPARE TRANSACTION` in PostgreSQL) makes several resource managers commit
atomically. It needs every participant to support it, and payment APIs do not. It also blocks: a
prepared transaction holds its locks until the coordinator decides, and if the coordinator dies the
locks stay until someone resolves them by hand. It couples the availability of every system to the
slowest one. That is why it is rare outside a single vendor's stack.

The usual design is a **saga**: a sequence of local transactions, each publishing an event that
triggers the next, with a **compensating** transaction for each step that can fail later:

1. Checkout: reserve stock, create the order as `awaiting_payment`, write `order.placed` (this exercise).
2. The payment service consumes `order.placed`, charges the card **with the order id as its own
   idempotency key**, and publishes `payment.succeeded` or `payment.failed`.
3. On `payment.succeeded`: mark the order `paid` and queue the confirmation email.
4. On `payment.failed`: the compensation releases the stock
   (`UPDATE products SET stock_qty = stock_qty + :qty`), marks the order `cancelled`, and records that
   it did so, so a redelivered `payment.failed` does not release the stock twice.

Every step is local, idempotent and retryable. The system is **eventually consistent**: for a short
time an order exists whose payment is not yet known, and the design makes that state explicit
(`awaiting_payment`) instead of pretending it cannot happen.

## Common mistakes

- Checking stock with a `SELECT` and decrementing it with a separate `UPDATE`.
- Generating the idempotency key on the server, per attempt, which makes every retry a new request.
- Storing the key but not the response, so a retry cannot be answered consistently.
- Calling external services (payment, email) inside the database transaction.
- Marking outbox events published before publishing them.
- Treating "exactly once" as something the network provides rather than something idempotent consumers
  build.
