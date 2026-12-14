-- Install only with explicit approval after the feature SQL and application
-- are staged. The job is registered with its matching settings disabled.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pg_cron WITH SCHEMA pg_catalog;
SELECT cron.schedule(
  'bloodonor-due-request-matching',
  '* * * * *',
  'SELECT matching_private.run_due_matches()'
);
COMMIT;
