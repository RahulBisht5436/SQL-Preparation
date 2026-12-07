-- 6.3: claim the oldest available job that no other worker has locked, in the same statement that
-- marks it running. SKIP LOCKED makes a worker pass over rows other workers hold instead of waiting.
BEGIN;
WITH next_job AS (
    SELECT job_id
    FROM   txn.jobs
    WHERE  status = 'queued' AND run_after <= now()
    ORDER  BY job_id
    LIMIT  1
    FOR UPDATE SKIP LOCKED
)
UPDATE txn.jobs AS j
SET    status = 'running', attempts = attempts + 1,
       locked_by = 'worker-' || :client_id, locked_at = now()
FROM   next_job
WHERE  j.job_id = next_job.job_id
RETURNING j.job_id \gset
INSERT INTO txn.job_runs (job_id, worker) VALUES (:job_id, 'worker-' || :client_id);
UPDATE txn.jobs SET status = 'done', finished_at = now() WHERE job_id = :job_id;
COMMIT;
