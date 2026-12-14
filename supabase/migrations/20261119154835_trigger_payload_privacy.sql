-- Trigger-to-Edge bodies contain identifiers only. Edge handlers load and
-- authorize current request/donor state; patient content never enters HTTP jobs.
BEGIN;
CREATE OR REPLACE FUNCTION public.handle_new_blood_request()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  donor_record RECORD;
  request_record RECORD;
  jwt TEXT;
  project_url TEXT;
  service_key TEXT;
  donors_found BOOLEAN := FALSE;
  cooldown_donors_found BOOLEAN := FALSE;
BEGIN
  request_record := NEW;

  -- Only fan out for live requests.
  IF request_record.status IS DISTINCT FROM 'active' THEN
    RETURN NEW;
  END IF;

  SELECT decrypted_secret INTO project_url FROM vault.decrypted_secrets WHERE name = 'SUPABASE_URL';
  SELECT decrypted_secret INTO service_key FROM vault.decrypted_secrets WHERE name = 'SUPABASE_SERVICE_ROLE_KEY';

  jwt := 'Bearer ' || service_key;

  -- Tier 1: available, eligible donors.
  FOR donor_record IN
    SELECT * FROM find_compatible_donors(
      request_record.blood_group,
      request_record.rh_factor,
      request_record.lat,
      request_record.lng,
      request_record.current_radius_km
    )
  LOOP
    donors_found := TRUE;
    INSERT INTO public.donor_responses (request_id, donor_id, status)
    VALUES (request_record.id, donor_record.id, 'notified');

    PERFORM net.http_post(
      url := project_url || '/functions/v1/send-emergency-notification',
      headers := jsonb_build_object('Content-Type', 'application/json', 'Authorization', jwt),
      body := jsonb_build_object('request_id', request_record.id, 'donor_id', donor_record.id)
    );
  END LOOP;

  -- Tier 2: cooldown donors (emergency override, wider radius).
  IF NOT donors_found THEN
    FOR donor_record IN
      SELECT * FROM find_cooldown_donors(
        request_record.blood_group,
        request_record.rh_factor,
        request_record.lat,
        request_record.lng,
        30
      )
    LOOP
      cooldown_donors_found := TRUE;
      INSERT INTO public.donor_responses (request_id, donor_id, status, is_cooldown_override)
      VALUES (request_record.id, donor_record.id, 'notified', true);

      PERFORM net.http_post(
        url := project_url || '/functions/v1/send-override-notification',
        headers := jsonb_build_object('Content-Type', 'application/json', 'Authorization', jwt),
        body := jsonb_build_object('request_id', request_record.id, 'donor_id', donor_record.id)
      );
    END LOOP;
  END IF;

  -- Tier 3: community SOS broadcast.
  IF NOT donors_found AND NOT cooldown_donors_found THEN
    PERFORM net.http_post(
      url := project_url || '/functions/v1/send-community-sos',
      headers := jsonb_build_object('Content-Type', 'application/json', 'Authorization', jwt),
      body := jsonb_build_object('request_id', request_record.id)
    );
  END IF;

  UPDATE public.blood_requests
  SET donors_notified = (SELECT count(*) FROM donor_responses WHERE request_id = request_record.id)
  WHERE id = request_record.id;

  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.handle_new_blood_request() FROM PUBLIC,anon,authenticated;
COMMIT;
