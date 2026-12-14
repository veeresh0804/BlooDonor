-- Apply after the reviewed Phase A baseline and before 30_notification_delivery.
-- No existing request is backfilled or automatically rematched.
BEGIN;

CREATE SCHEMA matching_private;
REVOKE ALL ON SCHEMA matching_private FROM PUBLIC, anon, authenticated;

CREATE TABLE matching_private.settings (
  singleton boolean PRIMARY KEY DEFAULT true CHECK (singleton),
  escalation_enabled boolean NOT NULL DEFAULT false,
  interval_minutes integer NOT NULL DEFAULT 5 CHECK (interval_minutes BETWEEN 1 AND 60),
  radius_step_km integer NOT NULL DEFAULT 10 CHECK (radius_step_km BETWEEN 5 AND 20),
  max_radius_km integer NOT NULL DEFAULT 30 CHECK (max_radius_km BETWEEN 10 AND 30),
  max_candidates integer NOT NULL DEFAULT 50 CHECK (max_candidates BETWEEN 1 AND 100)
);
ALTER TABLE matching_private.settings ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE matching_private.settings FROM PUBLIC, anon, authenticated;
INSERT INTO matching_private.settings DEFAULT VALUES;

ALTER TABLE public.donor_profiles
  ADD COLUMN matching_location_confirmed boolean NOT NULL DEFAULT false,
  ADD CONSTRAINT valid_donor_matching_location CHECK (
    NOT matching_location_confirmed OR (
      lat IS NOT NULL AND lat BETWEEN -90 AND 90 AND
      lng IS NOT NULL AND lng BETWEEN -180 AND 180 AND
      radius_km IS NOT NULL AND radius_km BETWEEN 5 AND 30
    )
  );

ALTER TABLE public.hospitals
  ADD COLUMN matching_location_confirmed boolean NOT NULL DEFAULT false,
  ADD CONSTRAINT valid_hospital_matching_location CHECK (
    NOT matching_location_confirmed OR (
      lat IS NOT NULL AND lat BETWEEN -90 AND 90 AND
      lng IS NOT NULL AND lng BETWEEN -180 AND 180
    )
  );

-- Phase A grants writes by column. Allow a user to confirm their own
-- coordinates through the same RLS-protected profile write.
GRANT INSERT (matching_location_confirmed), UPDATE (matching_location_confirmed)
  ON public.donor_profiles, public.hospitals TO authenticated;

ALTER TABLE public.blood_requests ADD COLUMN next_matching_at timestamptz;

CREATE INDEX blood_requests_due_matching_idx
  ON public.blood_requests (next_matching_at, id)
  WHERE status IN ('active','escalating') AND next_matching_at IS NOT NULL;

-- Any historical duplicate blocks this step for review. No response is deleted.
CREATE UNIQUE INDEX donor_responses_request_donor_uidx
  ON public.donor_responses (request_id, donor_id);

CREATE FUNCTION matching_private.bind_request_location()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  hospital public.hospitals%ROWTYPE;
  matching_interval integer;
BEGIN
  IF NEW.status IS DISTINCT FROM 'active' THEN
    NEW.next_matching_at := NULL;
    RETURN NEW;
  END IF;

  SELECT h.* INTO hospital
  FROM public.hospitals h
  WHERE h.id = NEW.hospital_id AND h.verified IS TRUE
    AND h.matching_location_confirmed IS TRUE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'A verified hospital with saved coordinates is required';
  END IF;

  SELECT s.interval_minutes INTO STRICT matching_interval
  FROM matching_private.settings s;

  -- Derive coordinates, radius and first matching window on the server.
  NEW.lat := hospital.lat;
  NEW.lng := hospital.lng;
  NEW.city := hospital.city;
  NEW.current_radius_km := 10;
  NEW.next_matching_at := statement_timestamp() + make_interval(mins => matching_interval);
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION matching_private.bind_request_location()
  FROM PUBLIC, anon, authenticated;

CREATE TRIGGER bind_request_matching_location
BEFORE INSERT ON public.blood_requests
FOR EACH ROW EXECUTE FUNCTION matching_private.bind_request_location();

CREATE FUNCTION matching_private.guard_request_matching_state()
RETURNS trigger LANGUAGE plpgsql
SET search_path = pg_catalog, pg_temp AS $$
BEGIN
  IF current_user IN ('anon','authenticated') AND (
    NEW.lat IS DISTINCT FROM OLD.lat OR NEW.lng IS DISTINCT FROM OLD.lng OR
    NEW.current_radius_km IS DISTINCT FROM OLD.current_radius_km OR
    NEW.next_matching_at IS DISTINCT FROM OLD.next_matching_at
  ) THEN
    RAISE EXCEPTION 'Request matching state is server managed';
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION matching_private.guard_request_matching_state()
  FROM PUBLIC, anon, authenticated;

CREATE TRIGGER guard_request_matching_state
BEFORE UPDATE ON public.blood_requests
FOR EACH ROW EXECUTE FUNCTION matching_private.guard_request_matching_state();

CREATE FUNCTION matching_private.within_donor_radius(
  p_donor_lat numeric, p_donor_lng numeric, p_max_km integer,
  p_hospital_lat numeric, p_hospital_lng numeric
)
RETURNS boolean LANGUAGE sql IMMUTABLE STRICT
SET search_path = pg_catalog, pg_temp AS $$
  SELECT 6371 * acos(least(1.0::float8, greatest(-1.0::float8,
    cos(radians(p_hospital_lat::float8)) * cos(radians(p_donor_lat::float8)) *
    cos(radians((p_donor_lng - p_hospital_lng)::float8)) +
    sin(radians(p_hospital_lat::float8)) * sin(radians(p_donor_lat::float8))
  ))) <= p_max_km;
$$;
REVOKE ALL ON FUNCTION matching_private.within_donor_radius(
  numeric, numeric, integer, numeric, numeric
) FROM PUBLIC, anon, authenticated;

-- Use the existing compatibility, availability, DND and date-based cooldown
-- selectors. Apply the same donor preference cap before an initial or repeat
-- match. The ordinal preserves the existing selector's priority.
CREATE FUNCTION matching_private.insert_regular_matches(
  p_request public.blood_requests, p_radius integer, p_limit integer
)
RETURNS integer LANGUAGE plpgsql
SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  inserted_count integer;
BEGIN
  INSERT INTO public.donor_responses (request_id, donor_id, status)
  SELECT p_request.id, candidate.id, 'notified'
  FROM public.find_compatible_donors(
    p_request.blood_group, p_request.rh_factor, p_request.lat, p_request.lng, p_radius
  ) WITH ORDINALITY AS candidate
  WHERE candidate.matching_location_confirmed
    AND matching_private.within_donor_radius(
      candidate.lat, candidate.lng, candidate.radius_km, p_request.lat, p_request.lng
    )
    AND NOT EXISTS (
      SELECT 1 FROM public.donor_responses response
      WHERE response.request_id = p_request.id AND response.donor_id = candidate.id
    )
  ORDER BY candidate.ordinality
  LIMIT p_limit
  ON CONFLICT (request_id, donor_id) DO NOTHING;

  GET DIAGNOSTICS inserted_count = ROW_COUNT;
  RETURN inserted_count;
END;
$$;
REVOKE ALL ON FUNCTION matching_private.insert_regular_matches(
  public.blood_requests, integer, integer
) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.handle_new_blood_request()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  config matching_private.settings%ROWTYPE;
  inserted_count integer;
BEGIN
  IF NEW.status IS DISTINCT FROM 'active' OR NEW.units <= COALESCE(NEW.units_fulfilled, 0)
    OR NOT EXISTS (
      SELECT 1 FROM public.hospitals hospital
      WHERE hospital.id = NEW.hospital_id AND hospital.verified IS TRUE
    )
  THEN
    RETURN NEW;
  END IF;

  SELECT * INTO STRICT config FROM matching_private.settings;
  inserted_count := matching_private.insert_regular_matches(
    NEW, NEW.current_radius_km, config.max_candidates
  );
  IF inserted_count = 0 THEN
    -- Keep the initial clinical fallback. Scheduled rematching does not widen
    -- the cooldown override policy or add more cooldown matches.
    INSERT INTO public.donor_responses (
      request_id, donor_id, status, is_cooldown_override
    )
    SELECT NEW.id, candidate.id, 'notified', true
    FROM public.find_cooldown_donors(
      NEW.blood_group, NEW.rh_factor, NEW.lat, NEW.lng, 30
    ) WITH ORDINALITY AS candidate
    WHERE candidate.matching_location_confirmed
      AND matching_private.within_donor_radius(
        candidate.lat, candidate.lng, candidate.radius_km, NEW.lat, NEW.lng
      )
    ORDER BY candidate.ordinality
    LIMIT config.max_candidates
    ON CONFLICT (request_id, donor_id) DO NOTHING;
    GET DIAGNOSTICS inserted_count = ROW_COUNT;
  END IF;

  IF inserted_count = 0
    AND to_regprocedure('notification_private.enqueue_event(text,uuid,uuid)') IS NOT NULL
  THEN
    PERFORM notification_private.enqueue_event('community', NEW.id);
  END IF;

  UPDATE public.blood_requests
  SET donors_notified = inserted_count
  WHERE id = NEW.id;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.handle_new_blood_request() FROM PUBLIC, anon, authenticated;

CREATE FUNCTION matching_private.run_due_matches()
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, pg_temp AS $$
DECLARE
  config matching_private.settings%ROWTYPE;
  request_row public.blood_requests%ROWTYPE;
  next_radius integer;
  new_responses integer;
  processed_count integer := 0;
BEGIN
  SELECT * INTO STRICT config FROM matching_private.settings;
  IF NOT config.escalation_enabled THEN RETURN 0; END IF;

  FOR request_row IN
    SELECT request.*
    FROM public.blood_requests request
    WHERE request.status IN ('active','escalating')
      AND request.next_matching_at <= statement_timestamp()
      AND request.units > COALESCE(request.units_fulfilled, 0)
    ORDER BY request.next_matching_at, request.id
    LIMIT 20
    FOR UPDATE OF request SKIP LOCKED
  LOOP
    IF request_row.current_radius_km >= config.max_radius_km OR NOT EXISTS (
      SELECT 1 FROM public.hospitals hospital
      WHERE hospital.id = request_row.hospital_id AND hospital.verified IS TRUE
    ) THEN
      UPDATE public.blood_requests SET next_matching_at = NULL WHERE id = request_row.id;
      CONTINUE;
    END IF;

    next_radius := least(
      request_row.current_radius_km + config.radius_step_km,
      config.max_radius_km
    );
    new_responses := matching_private.insert_regular_matches(
      request_row, next_radius, config.max_candidates
    );

    UPDATE public.blood_requests
    SET status = 'escalating',
        current_radius_km = next_radius,
        donors_notified = COALESCE(donors_notified, 0) + new_responses,
        next_matching_at = CASE WHEN next_radius < config.max_radius_km
          THEN statement_timestamp() + make_interval(mins => config.interval_minutes)
        END
    WHERE id = request_row.id;
    processed_count := processed_count + 1;
  END LOOP;
  RETURN processed_count;
END;
$$;
REVOKE ALL ON FUNCTION matching_private.run_due_matches() FROM PUBLIC, anon, authenticated;

COMMIT;
