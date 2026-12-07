# Exercise 1 - Atomic transfers: explanation

## 1.1 and 1.2: reconciliation is how you notice broken atomicity

An order and its payment are written by different code paths, often by different services. If one
write succeeds and the other fails, nothing in the database complains; the data is simply wrong.
Reconciliation queries are the safety net: they compare two independent records of the same fact.

The query aggregates `order_items` and `payments` **separately** and only then joins them. Joining both
to `orders` first would pair every item with every payment, so order 3 (3 items, 2 payments) would
count each payment three times. This is the fan-out trap from Week 02, and in a reconciliation job it
produces false alarms on exactly the orders with split payments.

The 7 mismatches are all explained by status: cancelled and returned orders were never paid, or were
refunded to zero; pending orders have not been paid yet. A real job turns that knowledge into rules
("delivered and shipped orders must be paid in full; cancelled and returned must net to zero") and
alerts only on rows that break them, which here returns nothing. 1.2 is the cheaper version that
finance teams run daily: **control totals**. If billed and collected agree for the period, there is no
need to look at individual orders.

## 1.3: a transaction is the unit of "all or nothing"

Between `BEGIN` and `COMMIT`, the two balance updates and the transfer record either all become
visible together or none of them do. No other session can see account 1 debited without account 3
credited, because uncommitted changes are invisible to everyone else (that is isolation, the "I" in
ACID, doing its part).

The invariant `SUM(balance) = 2000.00` is how you **prove** a transfer is correct, and it is worth
turning into a test: run the transfer code, then assert the sum. Recording the transfer in
`txn.transfers` inside the same transaction matters too: a balance change with no matching record is
exactly the kind of inconsistency 1.1 would have to find later.

## 1.4: autocommit, and the aborted transaction

Outside `BEGIN`, psql commits **every statement on its own** (autocommit). The credit to account 2
committed, then the debit from account 5 failed its `CHECK (balance >= 0)`, and 150.00 appeared from
nowhere: `SUM(balance)` became `2150.00`. Crediting first makes the damage visible, but the order is not
the real problem; the missing transaction is.

Inside `BEGIN`, the failed statement puts the transaction into the **aborted** state. PostgreSQL then
refuses everything except `ROLLBACK` (or `ROLLBACK TO SAVEPOINT`), with
`ERROR: current transaction is aborted, commands ignored until end of transaction block`, and even
`COMMIT` answers `ROLLBACK`. This is deliberate: once one statement in a unit of work failed, carrying on
would commit half of it. (MySQL and SQL Server behave differently by default: an error usually fails
only the statement, and the transaction stays open, which is how half-applied transfers happen there.)

Autocommit defaults differ by client, which is why this bug survives code review:

| Client | Default |
| --- | --- |
| psql, JDBC, node-postgres, Go `database/sql` | Autocommit: each statement is its own transaction unless you begin one |
| Python psycopg 2 and 3 | An implicit transaction starts with the first statement and stays open until you commit |
| ORMs (Django, Rails, Hibernate) | Varies by setting; Django autocommits unless you use `transaction.atomic()` |

Relying on the constraint error is also fragile: the application learns about insufficient funds from
an exception. Checking in the same statement (`WHERE account_id = 5 AND balance >= 150.00`) turns it
into an ordinary result (`UPDATE 0`), with no race between a check and the update.

## 1.5: savepoints for deliberate partial success

`SAVEPOINT` marks a point inside a transaction; `ROLLBACK TO SAVEPOINT` undoes everything after it and
clears the aborted state, so the transaction can continue and commit the lines that worked. Each line
here is a small all-or-nothing unit (decrement Mumbai, increment Bengaluru) inside a larger one.

Use this only when the business really wants partial success, and report what was skipped. Two
operational notes for senior engineers:

- Each savepoint is a **subtransaction** with its own transaction ID once it writes. A transaction
  with more than 64 active subtransactions overflows a per-backend cache, and on busy servers that
  causes contention that slows down every session. Loops that open a savepoint per row (some ORMs and
  PL/pgSQL `EXCEPTION` blocks do this implicitly) are a known cause of production incidents.
- Releasing a savepoint (`RELEASE SAVEPOINT`) does not commit anything; only the outer `COMMIT` does.

## 1.6: a dead connection rolls back

When a connection ends without `COMMIT` (the client crashed, the network dropped, someone closed the
window, or `pg_terminate_backend` ended it), PostgreSQL rolls the transaction back. Atomicity covers
crashes of the server too: a transaction is durable only once its commit record is flushed to the
write-ahead log (WAL), and on restart the server replays the WAL up to the last commit.

The dangerous case is the opposite one: a connection that stays alive **idle in transaction**, for
example an application that ran `BEGIN` and then waited for a user or an HTTP call. It holds its locks
and its snapshot indefinitely, which blocks schema changes and stops `VACUUM` cleaning up (Exercise
3.5). `idle_in_transaction_session_timeout` ends such sessions automatically; production databases
usually set it, per role or per database, to somewhere between a few seconds and a few minutes.

## Common mistakes

- Forgetting that each statement autocommits, then "fixing" the order of the statements instead of
  adding a transaction.
- Catching the database error in application code and carrying on with the next statement on the same
  connection, which then fails with "current transaction is aborted".
- Reconciling by joining items and payments in one query and getting inflated totals.
- Using a savepoint per row in a large batch.
