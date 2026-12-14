-- Date-based eligibility after 017; no cooldown dates or flags are rewritten.
-- End date today is expired, matching the existing confirmation date boundary.
-- Unknown end dates with an active/unknown flag remain excluded pending review.
-- A future end date blocks ordinary matching/confirmation even if the flag is stale.
BEGIN;
CREATE OR REPLACE FUNCTION public.find_compatible_donors(
  recipient_blood_group blood_group,
  recipient_rh_factor rh_factor,
  hospital_lat DECIMAL,
  hospital_lng DECIMAL,
  radius_km INTEGER DEFAULT 10
)
RETURNS SETOF donor_profiles
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  recipient_label TEXT;
  compatible_groups TEXT[];
  -- Clamp the search radius so one RPC cannot harvest the whole table.
  effective_radius INTEGER := LEAST(GREATEST(radius_km, 1), 50);
BEGIN
  -- Only hospitals may run donor discovery (anon/jwt-less direct SQL
  -- and service_role are handled by the role check: NULL role means
  -- no JWT is present, e.g. trigger context internals / direct SQL).
  IF auth.role() IN ('anon', 'authenticated')
    AND NOT EXISTS (SELECT 1 FROM public.hospitals WHERE user_id = auth.uid())
  THEN
    RAISE EXCEPTION 'Only hospitals can search for donors';
  END IF;

  -- Build recipient label (e.g. 'O+').
  recipient_label := UPPER(recipient_blood_group::text) ||
    CASE WHEN recipient_rh_factor = 'positive' THEN '+' ELSE '-' END;

  -- Compatible DONOR groups for the given RECIPIENT (recipient view):
  -- O- receives from O- only; AB+ (universal recipient) receives all.
  compatible_groups := CASE recipient_label
    WHEN 'O-'  THEN ARRAY['o-negative']
    WHEN 'O+'  THEN ARRAY['o-negative', 'o-positive']
    WHEN 'A-'  THEN ARRAY['o-negative', 'a-negative']
    WHEN 'A+'  THEN ARRAY['o-negative', 'o-positive', 'a-negative', 'a-positive']
    WHEN 'B-'  THEN ARRAY['o-negative', 'b-negative']
    WHEN 'B+'  THEN ARRAY['o-negative', 'o-positive', 'b-negative', 'b-positive']
    WHEN 'AB-' THEN ARRAY['o-negative', 'a-negative', 'b-negative', 'ab-negative']
    WHEN 'AB+' THEN ARRAY['o-negative', 'o-positive', 'a-negative', 'a-positive', 'b-negative', 'b-positive', 'ab-negative', 'ab-positive']
    ELSE ARRAY[]::TEXT[]
  END;

  RETURN QUERY
  SELECT dp.*
  FROM donor_profiles dp
  WHERE dp.availability = true
    AND dp.dnd_mode = false
    AND (
      dp.cooldown_end_date <= CURRENT_DATE
      OR (dp.cooldown_end_date IS NULL AND dp.cooldown_active = false)
    )
    AND dp.lat IS NOT NULL
    AND dp.lng IS NOT NULL
    AND (
      -- Haversine distance in km; LEAST/GREATEST guards acos() domain.
      6371 * acos(
        LEAST(1.0::float8, GREATEST(-1.0::float8,
          cos(radians(hospital_lat))
          * cos(radians(dp.lat::float))
          * cos(radians(dp.lng::float) - radians(hospital_lng))
          + sin(radians(hospital_lat))
          * sin(radians(dp.lat::float))
        ))
      )
    ) <= effective_radius
    AND (dp.blood_group::text || '-' ||
         CASE WHEN dp.rh_factor = 'positive' THEN 'positive' ELSE 'negative' END)
        = ANY(compatible_groups)
  ORDER BY
    6371 * acos(
      LEAST(1.0::float8, GREATEST(-1.0::float8,
        cos(radians(hospital_lat))
        * cos(radians(dp.lat::float))
        * cos(radians(dp.lng::float) - radians(hospital_lng))
        + sin(radians(hospital_lat))
        * sin(radians(dp.lat::float))
      ))
    ) ASC;
END;
$$;

CREATE OR REPLACE FUNCTION public.find_cooldown_donors(
  recipient_blood_group blood_group,
  recipient_rh_factor rh_factor,
  hospital_lat DECIMAL,
  hospital_lng DECIMAL,
  radius_km INTEGER DEFAULT 30
)
RETURNS SETOF donor_profiles
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  recipient_label TEXT;
  compatible_groups TEXT[];
  effective_radius INTEGER := LEAST(GREATEST(radius_km, 1), 100);
BEGIN
  IF auth.role() IN ('anon', 'authenticated')
    AND NOT EXISTS (SELECT 1 FROM public.hospitals WHERE user_id = auth.uid())
  THEN
    RAISE EXCEPTION 'Only hospitals can search for donors';
  END IF;

  recipient_label := UPPER(recipient_blood_group::text) ||
    CASE WHEN recipient_rh_factor = 'positive' THEN '+' ELSE '-' END;

  -- Same recipient-view matrix as find_compatible_donors.
  compatible_groups := CASE recipient_label
    WHEN 'O-'  THEN ARRAY['o-negative']
    WHEN 'O+'  THEN ARRAY['o-negative', 'o-positive']
    WHEN 'A-'  THEN ARRAY['o-negative', 'a-negative']
    WHEN 'A+'  THEN ARRAY['o-negative', 'o-positive', 'a-negative', 'a-positive']
    WHEN 'B-'  THEN ARRAY['o-negative', 'b-negative']
    WHEN 'B+'  THEN ARRAY['o-negative', 'o-positive', 'b-negative', 'b-positive']
    WHEN 'AB-' THEN ARRAY['o-negative', 'a-negative', 'b-negative', 'ab-negative']
    WHEN 'AB+' THEN ARRAY['o-negative', 'o-positive', 'a-negative', 'a-positive', 'b-negative', 'b-positive', 'ab-negative', 'ab-positive']
    ELSE ARRAY[]::TEXT[]
  END;

  RETURN QUERY
  SELECT dp.*
  FROM donor_profiles dp
  WHERE dp.availability = true
    AND dp.dnd_mode = false
    AND dp.cooldown_end_date > CURRENT_DATE
    AND dp.lat IS NOT NULL
    AND dp.lng IS NOT NULL
    AND (
      6371 * acos(
        LEAST(1.0::float8, GREATEST(-1.0::float8,
          cos(radians(hospital_lat))
          * cos(radians(dp.lat::float))
          * cos(radians(dp.lng::float) - radians(hospital_lng))
          + sin(radians(hospital_lat))
          * sin(radians(dp.lat::float))
        ))
      )
    ) <= effective_radius
    AND (dp.blood_group::text || '-' ||
         CASE WHEN dp.rh_factor = 'positive' THEN 'positive' ELSE 'negative' END)
        = ANY(compatible_groups)
  ORDER BY dp.cooldown_end_date ASC;
END;
$$;

CREATE OR REPLACE FUNCTION public.confirm_donation_complete(
  p_request_id UUID,
  p_donor_id UUID,
  p_donation_type donation_type,
  p_units_donated INTEGER
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_cooldown_days INTEGER;
  v_hospital_id UUID;
  v_request_status request_status;
  v_response_status donor_response_status;
BEGIN
  IF p_request_id IS NULL OR p_donor_id IS NULL THEN
    RAISE EXCEPTION 'request and donor are required';
  END IF;
  IF p_units_donated IS NULL OR p_units_donated < 1 THEN
    RAISE EXCEPTION 'units must be >= 1';
  END IF;

  -- Authorization: only the hospital that owns the request may
  -- confirm (the Flutter app calls this from the hospital side).
  IF auth.role() IN ('anon', 'authenticated')
    AND NOT EXISTS (
      SELECT 1 FROM public.blood_requests br
      JOIN public.hospitals h ON h.id = br.hospital_id
      WHERE br.id = p_request_id AND h.user_id = auth.uid() AND h.verified
    )
  THEN
    RAISE EXCEPTION 'Only the requesting hospital can confirm a donation';
  END IF;

  v_cooldown_days := CASE p_donation_type
    WHEN 'whole_blood' THEN 90
    WHEN 'platelets' THEN 14
    WHEN 'plasma' THEN 28
    WHEN 'double_red_cells' THEN 180
    ELSE 90
  END;

  SELECT hospital_id INTO v_hospital_id FROM public.blood_requests WHERE id = p_request_id;
  IF v_hospital_id IS NULL THEN
    RAISE EXCEPTION 'blood request not found';
  END IF;

  -- Lock + validate the request: only active/escalating requests
  -- can accept a donation confirmation.
  SELECT status INTO v_request_status
  FROM public.blood_requests WHERE id = p_request_id FOR UPDATE;
  IF v_request_status NOT IN ('active', 'escalating') THEN
    RAISE EXCEPTION 'request is not active (status=%)', v_request_status;
  END IF;

  -- Lock + validate the response: must exist and not be donated yet.
  SELECT status INTO v_response_status
  FROM public.donor_responses
  WHERE request_id = p_request_id AND donor_id = p_donor_id FOR UPDATE;
  IF v_response_status IS NULL THEN
    RAISE EXCEPTION 'donor is not matched to this request';
  END IF;
  IF v_response_status NOT IN ('arrived', 'confirmed') THEN
    RAISE EXCEPTION 'donor must arrive before confirmation';
  END IF;
  IF v_response_status = 'donated' THEN
    RAISE EXCEPTION 'donation already recorded for this donor and request';
  END IF;

  -- Serialize confirmations across requests for the same donor.
  PERFORM 1 FROM public.donor_profiles WHERE id = p_donor_id FOR UPDATE;
  IF EXISTS (SELECT 1 FROM public.donor_profiles WHERE id = p_donor_id
    AND (cooldown_end_date > CURRENT_DATE
      OR (cooldown_active IS DISTINCT FROM false AND cooldown_end_date IS NULL))) THEN
    RAISE EXCEPTION 'donor is in cooldown; clinical review is required';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.donor_responses WHERE request_id = p_request_id
    AND donor_id = p_donor_id AND health_check_passed = true) THEN
    RAISE EXCEPTION 'health screening required';
  END IF;
  IF p_units_donated > (SELECT units - COALESCE(units_fulfilled,0) FROM public.blood_requests WHERE id = p_request_id) THEN
    RAISE EXCEPTION 'units exceed remaining request';
  END IF;
  -- 1. Mark response donated.
  UPDATE public.donor_responses
  SET status = 'donated', donated_at = NOW()
  WHERE request_id = p_request_id AND donor_id = p_donor_id;

  -- 2. Credit fulfilled units.
  UPDATE public.blood_requests
  SET units_fulfilled = units_fulfilled + p_units_donated
  WHERE id = p_request_id;

  -- 3. Start donor cooldown.
  UPDATE public.donor_profiles
  SET
    last_donation_date = CURRENT_DATE,
    donation_type_last = p_donation_type,
    cooldown_end_date = CURRENT_DATE + v_cooldown_days,
    cooldown_active = true
  WHERE id = p_donor_id;

  -- 4. Mint the certificate row (URL filled in later by edge fn).
  INSERT INTO public.donation_certificates (
    donor_response_id, donor_id, hospital_id, blood_group, donation_type,
    units_donated, hospital_name, city, donated_at, certificate_url
  )
  SELECT
    dr.id, p_donor_id, v_hospital_id, br.blood_group::text || '-' || br.rh_factor::text,
    p_donation_type, p_units_donated, h.hospital_name, h.city, CURRENT_DATE, NULL
  FROM donor_responses dr
  JOIN blood_requests br ON dr.request_id = br.id
  JOIN hospitals h ON br.hospital_id = h.id
  WHERE dr.request_id = p_request_id AND dr.donor_id = p_donor_id;

  -- 5. Update achievements (source of truth for points).
  INSERT INTO public.donor_achievements (donor_id, total_donations, lives_saved, points)
  VALUES (p_donor_id, 0, 0, 0)
  ON CONFLICT (donor_id) DO NOTHING;

  UPDATE public.donor_achievements
  SET
    total_donations = total_donations + 1,
    lives_saved = lives_saved + p_units_donated, -- 1 unit = 1 life saved
    points = points + 100, -- 100 points per donation
    updated_at = NOW()
  WHERE donor_id = p_donor_id;

  -- 6. Mirror points into donor_profiles (cached copy read by the UI).
  UPDATE public.donor_profiles dp
  SET points = da.points
  FROM public.donor_achievements da
  WHERE da.donor_id = p_donor_id AND dp.id = p_donor_id;
END;
$$;

-- CREATE OR REPLACE preserves grants; make the existing server-only discovery
-- boundary explicit so complete donor rows never become client-readable APIs.
REVOKE ALL ON FUNCTION public.find_compatible_donors(public.blood_group,public.rh_factor,numeric,numeric,integer) FROM PUBLIC,anon,authenticated;
REVOKE ALL ON FUNCTION public.find_cooldown_donors(public.blood_group,public.rh_factor,numeric,numeric,integer) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.find_compatible_donors(public.blood_group,public.rh_factor,numeric,numeric,integer),public.find_cooldown_donors(public.blood_group,public.rh_factor,numeric,numeric,integer) TO service_role;
COMMIT;
