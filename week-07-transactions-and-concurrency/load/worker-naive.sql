-- Exercise 6.2: a queue worker that picks the oldest queued job, marks it running, "sends the email"
-- (records a row in txn.job_runs) and marks it done. pgbench's :client_id names the worker.
BEGIN;
SELECT job_id FROM txn.jobs WHERE status = 'queued' ORDER BY job_id LIMIT 1 \gset
UPDATE txn.jobs
SET    status = 'running', attempts = attempts + 1, locked_by = 'worker-' || :client_id, locked_at = now()
WHERE  job_id = :job_id;
INSERT INTO txn.job_runs (job_id, worker) VALUES (:job_id, 'worker-' || :client_id);
UPDATE txn.jobs SET status = 'done', finished_at = now() WHERE job_id = :job_id;
COMMIT;
