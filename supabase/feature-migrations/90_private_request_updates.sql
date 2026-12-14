BEGIN;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_catalog.pg_class c
    WHERE c.oid = 'realtime.messages'::regclass AND c.relrowsecurity
  ) THEN
    RAISE EXCEPTION 'Realtime message row security must be enabled';
  END IF;
END;
$$;

-- Publish a refresh signal, without the underlying request row or donor data.
-- Existing Postgres Changes subscriptions to donor responses stay in place.
CREATE FUNCTION bloodonor_records.broadcast_hospital_request_update()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
  PERFORM realtime.send(
    '{}'::jsonb,
    'request_updated',
    'bloodonor-hospital-request:' || NEW.id::text,
    true
  );
  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  -- Realtime is a best-effort refresh hint. A delivery failure must not roll
  -- back request cancellation, expansion, or the donation that fulfilled it.
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION bloodonor_records.broadcast_hospital_request_update()
  FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER broadcast_hospital_request_update
  AFTER UPDATE OF status, units_fulfilled, current_radius_km, donors_notified
  ON public.blood_requests FOR EACH ROW WHEN (
    OLD.status IS DISTINCT FROM NEW.status
    OR OLD.units_fulfilled IS DISTINCT FROM NEW.units_fulfilled
    OR OLD.current_radius_km IS DISTINCT FROM NEW.current_radius_km
    OR OLD.donors_notified IS DISTINCT FROM NEW.donors_notified
  )
  EXECUTE FUNCTION bloodonor_records.broadcast_hospital_request_update();

CREATE POLICY "Hospital owners receive private request refresh signals"
  ON realtime.messages FOR SELECT TO authenticated
  USING (
    extension = 'broadcast'
    AND (SELECT realtime.topic()) LIKE 'bloodonor-hospital-request:%'
    AND EXISTS (
      SELECT 1
      FROM public.blood_requests r
      JOIN public.hospitals h ON h.id = r.hospital_id
      WHERE h.user_id = (SELECT auth.uid())
        AND 'bloodonor-hospital-request:' || r.id::text = (SELECT realtime.topic())
    )
  );

-- Existing policies on other Realtime channels cannot widen access here.
CREATE POLICY "Hospital request refresh channels require ownership"
  ON realtime.messages AS RESTRICTIVE FOR SELECT TO anon, authenticated
  USING (
    (coalesce((SELECT realtime.topic()), '') NOT LIKE 'bloodonor-hospital-request:%'
      AND coalesce(topic, '') NOT LIKE 'bloodonor-hospital-request:%'
    ) OR (
      extension = 'broadcast' AND EXISTS (
        SELECT 1
        FROM public.blood_requests r
        JOIN public.hospitals h ON h.id = r.hospital_id
        WHERE h.user_id = (SELECT auth.uid())
          AND 'bloodonor-hospital-request:' || r.id::text = (SELECT realtime.topic())
      )
    )
  );
CREATE POLICY "Hospital request refresh messages are server only"
  ON realtime.messages AS RESTRICTIVE FOR INSERT TO anon, authenticated
  WITH CHECK (
    coalesce((SELECT realtime.topic()), '') NOT LIKE 'bloodonor-hospital-request:%'
    AND coalesce(topic, '') NOT LIKE 'bloodonor-hospital-request:%'
  );

COMMIT;
