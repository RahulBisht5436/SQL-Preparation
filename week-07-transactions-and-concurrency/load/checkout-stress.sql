-- Exercise 7.4: many shoppers buy one Espresso Machine (product 13) through your txn.checkout
-- function. Keys are drawn from only 30 values, so most keys arrive several times: exactly what a
-- mobile app does when it retries a request after a timeout. The account is derived from the key,
-- so a repeated key always repeats the same request.
\set key random(1, 30)
SELECT txn.checkout('stress-' || :key, 1 + :key % 5, 13, 1);
