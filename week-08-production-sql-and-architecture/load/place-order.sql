-- Week 08, Exercise 7: shoppers buying seller 1's listing 1 through market.place_order, as the
-- application role. Keys come from only 3,000 values, so many requests are retries of an earlier one.
-- The customer is derived from the key, so a retried key always repeats the same request.
\set key random(1, 3000)
BEGIN;
SET LOCAL ROLE shop_app;
SELECT set_config('app.seller_id', '1', true);
SELECT market.place_order(1 + :key % 5000, 1, 1, md5('stress-' || :key)::uuid);
COMMIT;
