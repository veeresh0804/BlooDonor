-- Forward feature migration. Apply after the reconciled baseline and Phase A.
BEGIN;

CREATE UNIQUE INDEX ngos_workspace_user_uidx ON public.ngos (user_id);
CREATE INDEX ngo_donors_donor_lookup_idx ON public.ngo_donors (donor_id, joined_at DESC);
ALTER TABLE public.ngo_donors ADD COLUMN donor_consented_at timestamptz;
ALTER TABLE public.camps
  ADD COLUMN venue_address text,
  ADD COLUMN cancelled_at timestamptz;
CREATE INDEX camps_ngo_schedule_idx ON public.camps (ngo_id, date DESC, id);
CREATE INDEX camps_published_schedule_idx ON public.camps (date, id)
  WHERE cancelled_at IS NULL AND venue_address IS NOT NULL;
CREATE UNIQUE INDEX camps_active_publication_uidx
  ON public.camps (ngo_id, date, lower(title), lower(city), lower(venue_address))
  WHERE cancelled_at IS NULL AND venue_address IS NOT NULL;

CREATE SCHEMA ngo_internal;
REVOKE ALL ON SCHEMA ngo_internal FROM PUBLIC, anon, authenticated, service_role;

CREATE TABLE ngo_internal.membership_invites (
  ngo_id uuid PRIMARY KEY REFERENCES public.ngos (id) ON DELETE CASCADE,
  code_hash bytea NOT NULL UNIQUE,
  expires_at timestamptz NOT NULL,
  accepted_by_donor_id uuid REFERENCES public.donor_profiles (id) ON DELETE CASCADE
);
ALTER TABLE ngo_internal.membership_invites ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE ngo_internal.membership_invites FROM PUBLIC, anon, authenticated, service_role;

-- Clients use scoped RPCs for writes and directory/member projections.
DROP POLICY IF EXISTS "Authenticated can read ngos" ON public.ngos;
DROP POLICY IF EXISTS "Users can insert own ngo" ON public.ngos;
DROP POLICY IF EXISTS "Users can update own ngo" ON public.ngos;
CREATE POLICY "NGO owners can read their organization" ON public.ngos
  FOR SELECT TO authenticated USING (user_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS "Members can manage ngo links" ON public.ngo_donors;
DROP POLICY IF EXISTS "Members can delete ngo links" ON public.ngo_donors;

DROP POLICY IF EXISTS "Authenticated can read camps" ON public.camps;
DROP POLICY IF EXISTS "Ngos can insert own camps" ON public.camps;
DROP POLICY IF EXISTS "Ngos can manage own camps" ON public.camps;
DROP POLICY IF EXISTS "Ngos can delete own camps" ON public.camps;
CREATE POLICY "NGO owners can read their camps" ON public.camps
  FOR SELECT TO authenticated USING (
    EXISTS (SELECT 1 FROM public.ngos n WHERE n.id = camps.ngo_id AND n.user_id = (SELECT auth.uid()))
  );

REVOKE INSERT, UPDATE, DELETE ON public.ngos, public.camps, public.ngo_donors
  FROM PUBLIC, anon, authenticated;
REVOKE INSERT (user_id, ngo_name, registration_no, city, lat, lng),
       UPDATE (ngo_name, registration_no, city, lat, lng)
  ON public.ngos FROM PUBLIC, anon, authenticated;
REVOKE INSERT (ngo_id, donor_id, joined_at) ON public.ngo_donors FROM PUBLIC, anon, authenticated;
REVOKE INSERT (ngo_id, title, description, date, start_time, end_time, city, lat, lng),
       UPDATE (title, description, date, start_time, end_time, city, lat, lng)
  ON public.camps FROM PUBLIC, anon, authenticated;
GRANT SELECT (id, user_id, ngo_name, city, verified) ON public.ngos TO authenticated;
GRANT SELECT (id, ngo_id, title, description, date, city, venue_address, cancelled_at)
  ON public.camps TO authenticated;

CREATE FUNCTION public.enroll_ngo_workspace(p_name text, p_registration text, p_city text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  account_id uuid := auth.uid();
  organization_id uuid;
  name_value text := btrim(p_name);
  registration_value text := btrim(p_registration);
  city_value text := btrim(p_city);
BEGIN
  IF account_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.users u WHERE u.id = account_id AND u.role = 'ngo'
  ) THEN
    RAISE EXCEPTION 'NGO account required' USING ERRCODE = '42501';
  END IF;
  IF name_value IS NULL OR char_length(name_value) NOT BETWEEN 2 AND 120
     OR registration_value IS NULL OR char_length(registration_value) NOT BETWEEN 2 AND 100
     OR city_value IS NULL OR char_length(city_value) NOT BETWEEN 2 AND 100 THEN
    RAISE EXCEPTION 'Invalid organization details' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.ngos (user_id, ngo_name, registration_no, city, verified)
  VALUES (account_id, name_value, registration_value, city_value, false)
  ON CONFLICT (user_id) DO NOTHING
  RETURNING id INTO organization_id;
  IF organization_id IS NULL THEN
    SELECT n.id INTO STRICT organization_id FROM public.ngos n WHERE n.user_id = account_id;
  END IF;
  RETURN organization_id;
END;
$$;

CREATE FUNCTION public.publish_ngo_camp(
  p_ngo_id uuid, p_title text, p_description text, p_date date, p_city text, p_venue text
)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  camp_id uuid;
  title_value text := btrim(p_title);
  description_value text := nullif(btrim(p_description), '');
  city_value text := btrim(p_city);
  venue_value text := btrim(p_venue);
  current_local_date date := (statement_timestamp() AT TIME ZONE 'Asia/Kolkata')::date;
BEGIN
  PERFORM 1 FROM public.ngos n
  JOIN public.users u ON u.id = n.user_id AND u.role = 'ngo'
  WHERE n.id = p_ngo_id AND n.user_id = auth.uid() AND n.verified IS TRUE
  FOR SHARE OF n;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Verified organization ownership required' USING ERRCODE = '42501';
  END IF;
  IF title_value IS NULL OR char_length(title_value) NOT BETWEEN 2 AND 120
     OR char_length(description_value) > 1000
     OR city_value IS NULL OR char_length(city_value) NOT BETWEEN 2 AND 100
     OR venue_value IS NULL OR char_length(venue_value) NOT BETWEEN 5 AND 240
     OR p_date IS NULL OR p_date < current_local_date OR p_date > current_local_date + interval '1 year' THEN
    RAISE EXCEPTION 'Invalid camp details' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.camps (ngo_id, title, description, date, city, venue_address)
  VALUES (p_ngo_id, title_value, description_value, p_date, city_value, venue_value)
  ON CONFLICT DO NOTHING
  RETURNING id INTO camp_id;
  IF camp_id IS NULL THEN
    SELECT c.id INTO camp_id FROM public.camps c
    WHERE c.ngo_id = p_ngo_id AND c.date = p_date AND c.cancelled_at IS NULL
      AND lower(c.title) = lower(title_value) AND lower(c.city) = lower(city_value)
      AND lower(c.venue_address) = lower(venue_value)
      AND c.description IS NOT DISTINCT FROM description_value;
    IF camp_id IS NULL THEN
      RAISE EXCEPTION 'Camp already scheduled for this name, date and venue' USING ERRCODE = '23505';
    END IF;
  END IF;
  RETURN camp_id;
END;
$$;

CREATE FUNCTION public.cancel_ngo_camp(p_ngo_id uuid, p_camp_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  UPDATE public.camps c
  SET cancelled_at = coalesce(c.cancelled_at, statement_timestamp())
  FROM public.ngos n
  JOIN public.users u ON u.id = n.user_id AND u.role = 'ngo'
  WHERE c.id = p_camp_id AND c.ngo_id = p_ngo_id AND n.id = c.ngo_id AND n.user_id = auth.uid()
    AND (c.cancelled_at IS NOT NULL OR c.date >= (statement_timestamp() AT TIME ZONE 'Asia/Kolkata')::date);
  RETURN FOUND;
END;
$$;

CREATE FUNCTION public.list_published_ngo_camps()
RETURNS TABLE(camp_id uuid, organization_name text, title text, description text, date date, city text, venue_address text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT c.id, n.ngo_name, c.title, c.description, c.date, c.city, c.venue_address
  FROM public.camps c
  JOIN public.ngos n ON n.id = c.ngo_id AND n.verified IS TRUE
  WHERE EXISTS (SELECT 1 FROM public.users u WHERE u.id = auth.uid() AND u.role = 'donor')
    AND c.cancelled_at IS NULL AND c.venue_address IS NOT NULL
    AND c.date >= (statement_timestamp() AT TIME ZONE 'Asia/Kolkata')::date
  ORDER BY c.date, c.id
  LIMIT 50;
$$;

CREATE FUNCTION public.create_ngo_membership_invite(p_ngo_id uuid)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  invite_code text := gen_random_uuid()::text;
BEGIN
  PERFORM 1 FROM public.ngos n
  JOIN public.users u ON u.id = n.user_id AND u.role = 'ngo'
  WHERE n.id = p_ngo_id AND n.user_id = auth.uid() AND n.verified IS TRUE
  FOR SHARE OF n;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Verified organization ownership required' USING ERRCODE = '42501';
  END IF;
  INSERT INTO ngo_internal.membership_invites (ngo_id, code_hash, expires_at)
  VALUES (p_ngo_id, sha256(convert_to(invite_code, 'UTF8')), statement_timestamp() + interval '24 hours')
  ON CONFLICT (ngo_id) DO UPDATE
    SET code_hash = EXCLUDED.code_hash, expires_at = EXCLUDED.expires_at, accepted_by_donor_id = NULL;
  RETURN invite_code;
END;
$$;

CREATE FUNCTION public.inspect_ngo_membership_invite(p_code uuid)
RETURNS TABLE(ngo_id uuid, organization_name text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT n.id, n.ngo_name
  FROM ngo_internal.membership_invites i
  JOIN public.ngos n ON n.id = i.ngo_id AND n.verified IS TRUE
  WHERE EXISTS (
    SELECT 1 FROM public.users u
    JOIN public.donor_profiles d ON d.user_id = u.id
    WHERE u.id = auth.uid() AND u.role = 'donor'
  )
    AND i.code_hash = sha256(convert_to(p_code::text, 'UTF8'))
    AND i.accepted_by_donor_id IS NULL
    AND i.expires_at > statement_timestamp();
$$;

CREATE FUNCTION public.accept_ngo_membership_invite(p_ngo_id uuid, p_code uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  donor_profile_id uuid;
  prior_acceptance uuid;
BEGIN
  SELECT d.id INTO donor_profile_id
  FROM public.donor_profiles d
  JOIN public.users u ON u.id = d.user_id AND u.role = 'donor'
  WHERE d.user_id = auth.uid()
  FOR KEY SHARE OF d;
  IF donor_profile_id IS NULL THEN
    RAISE EXCEPTION 'Donor profile required' USING ERRCODE = '42501';
  END IF;

  PERFORM 1 FROM public.ngos n WHERE n.id = p_ngo_id AND n.verified IS TRUE FOR SHARE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Invitation unavailable' USING ERRCODE = '22023';
  END IF;
  SELECT i.accepted_by_donor_id INTO prior_acceptance
  FROM ngo_internal.membership_invites i
  WHERE i.ngo_id = p_ngo_id AND i.code_hash = sha256(convert_to(p_code::text, 'UTF8'))
    AND i.expires_at > statement_timestamp()
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Invitation unavailable' USING ERRCODE = '22023';
  END IF;
  IF prior_acceptance IS NOT NULL THEN
    IF prior_acceptance = donor_profile_id AND EXISTS (
      SELECT 1 FROM public.ngo_donors d
      WHERE d.ngo_id = p_ngo_id AND d.donor_id = donor_profile_id AND d.donor_consented_at IS NOT NULL
    ) THEN
      RETURN p_ngo_id;
    END IF;
    RAISE EXCEPTION 'Invitation unavailable' USING ERRCODE = '22023';
  END IF;
  UPDATE ngo_internal.membership_invites SET accepted_by_donor_id = donor_profile_id WHERE ngo_id = p_ngo_id;
  INSERT INTO public.ngo_donors AS existing (ngo_id, donor_id, is_trained_verified, donor_consented_at)
  VALUES (p_ngo_id, donor_profile_id, false, statement_timestamp())
  ON CONFLICT (ngo_id, donor_id) DO UPDATE
    SET donor_consented_at = coalesce(existing.donor_consented_at, EXCLUDED.donor_consented_at),
        joined_at = CASE WHEN existing.donor_consented_at IS NULL
          THEN EXCLUDED.donor_consented_at ELSE existing.joined_at END;
  RETURN p_ngo_id;
END;
$$;

CREATE FUNCTION public.list_ngo_workspace_members(p_ngo_id uuid)
RETURNS TABLE(donor_id uuid, donor_name text, joined_at timestamptz, has_consent boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT d.donor_id,
    CASE WHEN d.donor_consented_at IS NOT NULL THEN donor.name END,
    d.joined_at, d.donor_consented_at IS NOT NULL
  FROM public.ngo_donors d
  JOIN public.ngos n ON n.id = d.ngo_id
  JOIN public.users owner ON owner.id = n.user_id AND owner.role = 'ngo'
  JOIN public.donor_profiles dp ON dp.id = d.donor_id
  LEFT JOIN public.users donor ON donor.id = dp.user_id
  WHERE d.ngo_id = p_ngo_id AND n.user_id = auth.uid()
  ORDER BY d.joined_at DESC NULLS LAST, d.donor_id;
$$;

CREATE FUNCTION public.list_my_ngo_memberships()
RETURNS TABLE(ngo_id uuid, organization_name text, joined_at timestamptz, has_consent boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT n.id, n.ngo_name, d.joined_at, d.donor_consented_at IS NOT NULL
  FROM public.ngo_donors d
  JOIN public.ngos n ON n.id = d.ngo_id
  JOIN public.donor_profiles dp ON dp.id = d.donor_id
  JOIN public.users u ON u.id = dp.user_id AND u.role = 'donor'
  WHERE dp.user_id = auth.uid()
  ORDER BY d.joined_at DESC NULLS LAST, n.id;
$$;

CREATE FUNCTION public.remove_ngo_workspace_member(p_ngo_id uuid, p_donor_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.ngos n JOIN public.users u ON u.id = n.user_id AND u.role = 'ngo'
    WHERE n.id = p_ngo_id AND n.user_id = auth.uid()
  ) THEN
    RAISE EXCEPTION 'Organization ownership required' USING ERRCODE = '42501';
  END IF;
  DELETE FROM public.ngo_donors WHERE ngo_id = p_ngo_id AND donor_id = p_donor_id;
  RETURN true;
END;
$$;

CREATE FUNCTION public.leave_ngo_membership(p_ngo_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.users u WHERE u.id = auth.uid() AND u.role = 'donor') THEN
    RAISE EXCEPTION 'Donor account required' USING ERRCODE = '42501';
  END IF;
  DELETE FROM public.ngo_donors d
  USING public.donor_profiles dp
  WHERE d.ngo_id = p_ngo_id AND d.donor_id = dp.id AND dp.user_id = auth.uid();
  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION
  public.enroll_ngo_workspace(text, text, text),
  public.publish_ngo_camp(uuid, text, text, date, text, text),
  public.cancel_ngo_camp(uuid, uuid),
  public.list_published_ngo_camps(),
  public.create_ngo_membership_invite(uuid),
  public.inspect_ngo_membership_invite(uuid),
  public.accept_ngo_membership_invite(uuid, uuid),
  public.list_ngo_workspace_members(uuid),
  public.list_my_ngo_memberships(),
  public.remove_ngo_workspace_member(uuid, uuid),
  public.leave_ngo_membership(uuid)
FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION
  public.enroll_ngo_workspace(text, text, text),
  public.publish_ngo_camp(uuid, text, text, date, text, text),
  public.cancel_ngo_camp(uuid, uuid),
  public.list_published_ngo_camps(),
  public.create_ngo_membership_invite(uuid),
  public.inspect_ngo_membership_invite(uuid),
  public.accept_ngo_membership_invite(uuid, uuid),
  public.list_ngo_workspace_members(uuid),
  public.list_my_ngo_memberships(),
  public.remove_ngo_workspace_member(uuid, uuid),
  public.leave_ngo_membership(uuid)
TO authenticated;

COMMIT;
