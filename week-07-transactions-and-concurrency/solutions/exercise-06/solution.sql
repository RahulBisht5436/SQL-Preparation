-- =============================================================================
-- Week 07 - Exercise 6: A job queue in SQL
-- 6.1 runs on ShopSphere (auto-checked). The rest runs on txn (rebuild it with setup.sql).
-- This file runs top to bottom in one psql session; the pgbench runs are described in comments.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 6.1 Queue health as of 2025-01-01 00:00
-- A fixed "now" keeps the answer reproducible; a real dashboard uses now().
-- Expected: 4 | 2024-09-02 11:45:00 | 120 days 12:15:00
-- -----------------------------------------------------------------------------
-- @check 6.1 columns=pending_orders,oldest,oldest_age
SELECT COUNT(*)                                        AS pending_orders,
       MIN(order_date)                                 AS oldest,
       TIMESTAMP '2025-01-01 00:00' - MIN(order_date)  AS oldest_age
FROM   orders
WHERE  status = 'pending';
-- Queue age (the oldest item's wait) is the metric to alert on: a queue with 4 items that has
-- not moved for four months is worse than a queue with 10,000 items that clears every minute.

-- Reset the txn queue before each run:
TRUNCATE txn.job_runs;
UPDATE txn.jobs SET status = 'queued', attempts = 0, locked_by = NULL, locked_at = NULL,
                    finished_at = NULL, last_error = NULL, run_after = now();

-- -----------------------------------------------------------------------------
-- 6.2 The naive worker (load/worker-naive.sql), 4 workers x 250 transactions
--   PowerShell: Get-Content week-07-transactions-and-concurrency/load/worker-naive.sql -Raw |
--               docker exec -i sql-practice-db pgbench -n -U learner -d sql_practice -c 4 -j 2 -t 250 -f -
-- Then count:
-- -----------------------------------------------------------------------------
SELECT COUNT(*)                            AS runs,
       COUNT(DISTINCT job_id)              AS distinct_jobs,
       COUNT(*) - COUNT(DISTINCT job_id)   AS duplicate_runs,
       (SELECT COUNT(*) FROM txn.jobs WHERE status = 'queued') AS still_queued
FROM   txn.job_runs;
-- After the naive run: 1000 | 384 | 616 | 616.
-- Workers read the same "oldest queued job" before any of them marked it, so 616 emails went out
-- twice (or more) and 616 jobs were never sent. pgbench reported 1000 successful transactions.

-- -----------------------------------------------------------------------------
-- 6.3 The SKIP LOCKED worker (pgbench-worker-skip-locked.sql in this folder)
-- An index that contains only queued jobs keeps the claim fast however large the history grows:
-- -----------------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS jobs_queued_idx ON txn.jobs (job_id) WHERE status = 'queued';

-- The claim, as one statement (the pgbench file wraps it with the "work" and the completion):
--   WITH next_job AS (
--       SELECT job_id FROM txn.jobs
--       WHERE  status = 'queued' AND run_after <= now()
--       ORDER  BY job_id
--       LIMIT  1
--       FOR UPDATE SKIP LOCKED
--   )
--   UPDATE txn.jobs AS j
--   SET    status = 'running', attempts = attempts + 1, locked_by = :worker, locked_at = now()
--   FROM   next_job
--   WHERE  j.job_id = next_job.job_id
--   RETURNING j.job_id;
-- After 4 workers x 250 (reset the queue first), the same counting query returns:
--   1000 | 1000 | 0 | 0      every job ran exactly once, none left behind (and it was faster:
--                            1,600 tps against 1,100 for the broken version)

-- -----------------------------------------------------------------------------
-- 6.4 FOR UPDATE versus FOR UPDATE SKIP LOCKED, with 5 ms of work per job (4 x 100 jobs)
-- Add "SELECT pg_sleep(0.005);" after the claim in the pgbench file, then run it twice, once with
-- SKIP LOCKED removed:
--   FOR UPDATE              141 tps   average latency 28 ms   0 duplicates
--   FOR UPDATE SKIP LOCKED  543 tps   average latency  7 ms   0 duplicates
-- Both are correct. Without SKIP LOCKED every worker queues on the same head-of-queue row, waits for
-- its holder to commit, then moves on to the next row: four workers do the work of one.
-- -----------------------------------------------------------------------------

-- -----------------------------------------------------------------------------
-- 6.5 Failures, retries and crashed workers
-- Pattern: the claim COMMITS (status = 'running' is visible to everyone), the work happens outside
-- any transaction, and a second short transaction records the outcome. locked_at acts as a lease.
-- -----------------------------------------------------------------------------

-- Success:
--   UPDATE txn.jobs SET status = 'done', finished_at = now(), locked_by = NULL, locked_at = NULL
--   WHERE  job_id = :job_id AND locked_by = :worker;

-- Failure: retry with exponential back-off (30 s, 1 min, 2 min...), give up after max_attempts.
-- "AND locked_by = :worker" stops a worker whose lease already expired from overwriting the job.
-- Demonstrated on job 1, failing three times in a row:
UPDATE txn.jobs SET run_after = now() WHERE job_id = 1;
UPDATE txn.jobs SET status = 'running', attempts = attempts + 1, locked_by = 'worker-1', locked_at = now()
WHERE  job_id = 1 AND status = 'queued';
UPDATE txn.jobs
SET    status     = CASE WHEN attempts >= max_attempts THEN 'failed' ELSE 'queued' END,
       run_after  = now() + make_interval(secs => 30 * power(2, attempts - 1)),
       last_error = 'SMTP 451: try again later',
       locked_by  = NULL,
       locked_at  = NULL
WHERE  job_id = 1 AND status = 'running' AND locked_by = 'worker-1';
SELECT job_id, status, attempts, run_after - now() AS retry_in FROM txn.jobs WHERE job_id = 1;
-- Repeating claim + failure gives: queued/1/30 s, queued/2/1 min, then failed/3: a dead letter
-- for a human to inspect, with last_error saying why.

-- Crashed worker: job 2 was claimed by worker-9, which stopped 10 minutes ago.
UPDATE txn.jobs SET status = 'running', attempts = 1, locked_by = 'worker-9',
                    locked_at = now() - interval '10 minutes'
WHERE  job_id = 2;
-- A reaper (cron, or every worker before it claims) returns expired leases to the queue:
UPDATE txn.jobs
SET    status     = CASE WHEN attempts >= max_attempts THEN 'failed' ELSE 'queued' END,
       last_error = 'lease expired: ' || locked_by || ' stopped responding',
       locked_by  = NULL,
       locked_at  = NULL
WHERE  status = 'running'
  AND  locked_at < now() - interval '5 minutes'
RETURNING job_id, status, attempts, last_error;
-- 2 | queued | 1 | lease expired: worker-9 stopped responding
-- The lease must be longer than the slowest legitimate job, or a slow job runs twice.

-- -----------------------------------------------------------------------------
-- 6.6 A singleton job with an advisory lock
-- -----------------------------------------------------------------------------
-- B1 must run in a SECOND session: the same session can take the same advisory lock again (the
-- locks stack, and each needs its own unlock), so running this file alone prints t for B1 too.
/* A1 */ SELECT pg_try_advisory_lock(hashtext('shopsphere:nightly-cleanup')) AS got_it;   -- t: run it
/* B1 */ SELECT pg_try_advisory_lock(hashtext('shopsphere:nightly-cleanup')) AS got_it;   -- f: skip
/* A2 */ SELECT pg_advisory_unlock(hashtext('shopsphere:nightly-cleanup')) AS released;   -- t
SELECT pg_advisory_unlock_all();   -- tidy up when the whole file ran in one session
-- A session-level advisory lock is held until unlocked or until the session ends, so a crashed
-- instance releases it automatically. The transaction-level variant, pg_try_advisory_xact_lock,
-- releases at COMMIT and suits work done in one transaction. Behind a transaction-pooling proxy
-- (PgBouncer in transaction mode), only the xact variant is safe.
SELECT locktype, objid, mode, granted FROM pg_locks WHERE locktype = 'advisory';

-- Leave the queue clean:
TRUNCATE txn.job_runs;
UPDATE txn.jobs SET status = 'queued', attempts = 0, locked_by = NULL, locked_at = NULL,
                    finished_at = NULL, last_error = NULL, run_after = now();
