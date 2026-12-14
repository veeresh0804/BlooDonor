-- Optional scheduling component. Uses the reviewed notification worker and
-- keeps outbound invocation disabled until explicitly enabled by an operator.
BEGIN;

CREATE EXTENSION IF NOT EXISTS pg_cron;

CREATE TABLE notification_private.worker_settings (
  singleton boolean PRIMARY KEY DEFAULT true CHECK (singleton),
  enabled boolean NOT NULL DEFAULT false
);
ALTER TABLE notification_private.worker_settings ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON notification_private.worker_settings FROM PUBLIC, anon, authenticated, service_role;
INSERT INTO notification_private.worker_settings (singleton) VALUES (true);

SELECT cron.schedule(
  'bloodonor-notification-outbox',
  '30 seconds',
  $job$SELECT notification_private.prune();
    SELECT notification_private.wake_worker()
    WHERE EXISTS (SELECT 1 FROM notification_private.worker_settings WHERE enabled)$job$
);

COMMIT;
