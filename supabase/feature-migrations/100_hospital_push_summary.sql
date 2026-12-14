BEGIN;

-- Only the request's hospital can read this aggregate. Device tokens, donor
-- identifiers and transport receipts stay inside the notification schema.
CREATE FUNCTION public.get_hospital_push_summary(p_request_id uuid)
RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  actor uuid := auth.uid();
  result jsonb;
BEGIN
  IF actor IS NULL OR NOT EXISTS (
    SELECT 1
    FROM public.blood_requests r
    JOIN public.hospitals h ON h.id = r.hospital_id
    JOIN public.users u ON u.id = h.user_id AND u.role = 'hospital'
    WHERE r.id = p_request_id AND h.user_id = actor
  ) THEN
    RAISE EXCEPTION 'Hospital request access required' USING ERRCODE = '42501';
  END IF;

  WITH events AS MATERIALIZED (
    SELECT e.id, e.expires_at, e.fanout_complete
    FROM notification_private.events e
    WHERE e.request_id = p_request_id
  ), event_totals AS (
    SELECT count(*) AS total,
      count(*) FILTER (WHERE NOT fanout_complete AND expires_at > now()) AS pending_fanout
    FROM events
  ), deliveries AS (
    SELECT
      count(*) FILTER (WHERE d.outcome = 'sent') AS accepted,
      count(*) FILTER (WHERE d.outcome = 'pending' AND e.expires_at > now()) AS pending,
      count(*) FILTER (WHERE d.outcome = 'failed') AS failed,
      count(*) FILTER (WHERE d.outcome = 'skipped') AS skipped,
      count(*) FILTER (WHERE d.outcome = 'pending' AND e.expires_at <= now()) AS expired
    FROM events e
    JOIN notification_private.deliveries d ON d.event_id = e.id
  )
  SELECT jsonb_build_object(
    'events', event_totals.total,
    'awaiting_recipients', event_totals.pending_fanout,
    'accepted', deliveries.accepted,
    'pending', deliveries.pending,
    'failed', deliveries.failed,
    'skipped', deliveries.skipped,
    'expired', deliveries.expired,
    'observed_at', statement_timestamp()
  ) INTO result
  FROM event_totals CROSS JOIN deliveries;
  RETURN result;
END;
$$;

REVOKE ALL ON FUNCTION public.get_hospital_push_summary(uuid)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_hospital_push_summary(uuid) TO authenticated;

COMMIT;
