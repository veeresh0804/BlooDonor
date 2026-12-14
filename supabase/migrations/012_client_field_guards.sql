-- Forward-only privileged-field protection. Apply after 011; no data is deleted.
BEGIN;
CREATE OR REPLACE FUNCTION public.guard_client_fields()
RETURNS trigger LANGUAGE plpgsql SET search_path = public, pg_temp AS $$
DECLARE forbidden text[]; field text;
BEGIN
  -- SECURITY DEFINER RPCs and administrative SQL run as their trusted owner.
  IF current_user NOT IN ('authenticated', 'anon') THEN RETURN NEW; END IF;
  IF TG_TABLE_NAME = 'users' THEN
    IF TG_OP = 'UPDATE' AND NEW.role IS DISTINCT FROM OLD.role THEN RAISE EXCEPTION 'role is immutable'; END IF;
  ELSIF TG_TABLE_NAME = 'hospitals' THEN
    forbidden := ARRAY['verified','verified_at'];
    IF TG_OP = 'INSERT' AND (COALESCE(NEW.verified,false) OR NEW.verified_at IS NOT NULL) THEN RAISE EXCEPTION 'verification is server managed'; END IF;
  ELSIF TG_TABLE_NAME = 'donor_profiles' THEN
    forbidden := ARRAY['points','last_donation_date','donation_type_last','cooldown_end_date','cooldown_active'];
    IF TG_OP = 'INSERT' AND (COALESCE(NEW.points,0) <> 0 OR COALESCE(NEW.cooldown_active,false) OR NEW.last_donation_date IS NOT NULL OR NEW.cooldown_end_date IS NOT NULL OR NEW.donation_type_last IS NOT NULL) THEN RAISE EXCEPTION 'donation history is server managed'; END IF;
  ELSIF TG_TABLE_NAME = 'blood_requests' THEN
    IF NEW.units IS NULL OR NEW.units < 1 OR NEW.units > 100 THEN RAISE EXCEPTION 'invalid units'; END IF;
    IF TG_OP = 'INSERT' THEN
      IF NOT EXISTS (SELECT 1 FROM public.hospitals h WHERE h.id = NEW.hospital_id AND h.user_id = auth.uid() AND h.verified) THEN RAISE EXCEPTION 'verified hospital required'; END IF;
      IF NEW.units < 1 OR NEW.units > 100 OR COALESCE(NEW.units_fulfilled,0) <> 0 OR NEW.status <> 'active' THEN RAISE EXCEPTION 'invalid new request'; END IF;
    ELSE
      forbidden := ARRAY['hospital_id','blood_group','rh_factor','units_fulfilled','donors_notified'];
      IF OLD.status IN ('fulfilled','cancelled') AND to_jsonb(NEW) IS DISTINCT FROM to_jsonb(OLD) THEN RAISE EXCEPTION 'request is closed'; END IF;
      IF NEW.status = 'fulfilled' AND NEW.status IS DISTINCT FROM OLD.status THEN RAISE EXCEPTION 'fulfilment is server managed'; END IF;
    END IF;
  ELSIF TG_TABLE_NAME = 'donor_responses' THEN
    IF TG_OP = 'INSERT' THEN RAISE EXCEPTION 'matching is server managed'; END IF;
    forbidden := ARRAY['request_id','donor_id','is_cooldown_override','cooldown_days_remaining','donated_at'];
    IF NOT EXISTS (SELECT 1 FROM public.blood_requests br WHERE br.id = OLD.request_id AND br.status IN ('active','escalating')) THEN RAISE EXCEPTION 'request is closed'; END IF;
    IF NEW.status = 'donated' OR OLD.status = 'donated' THEN RAISE EXCEPTION 'donation is server managed'; END IF;
    IF NEW.status IS DISTINCT FROM OLD.status AND NOT (
      (OLD.status = 'notified' AND NEW.status IN ('accepted','stepped_back')) OR
      (OLD.status = 'accepted' AND NEW.status IN ('on_the_way','stepped_back','accident')) OR
      (OLD.status IN ('on_the_way','delayed') AND NEW.status IN ('arrived','on_the_way','delayed','accident','stepped_back')) OR
      (OLD.status = 'arrived' AND NEW.status IN ('confirmed','stepped_back'))
    ) THEN RAISE EXCEPTION 'invalid response transition'; END IF;
    IF NEW.status = 'accepted' AND NEW.health_check_passed IS DISTINCT FROM true THEN RAISE EXCEPTION 'health screening required'; END IF;
  END IF;
  IF TG_OP = 'UPDATE' THEN
    FOREACH field IN ARRAY COALESCE(forbidden,ARRAY[]::text[]) LOOP
      IF to_jsonb(NEW)->field IS DISTINCT FROM to_jsonb(OLD)->field THEN RAISE EXCEPTION 'field % is server managed', field; END IF;
    END LOOP;
  END IF;
  RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION public.guard_client_fields() FROM PUBLIC;
DO $$ DECLARE t text; BEGIN
  FOREACH t IN ARRAY ARRAY['users','hospitals','donor_profiles','blood_requests','donor_responses'] LOOP
    EXECUTE format('CREATE TRIGGER guard_client_fields BEFORE INSERT OR UPDATE ON public.%I FOR EACH ROW EXECUTE FUNCTION public.guard_client_fields()',t);
  END LOOP;
END $$;
-- Donors may refer contacts only to open requests; contacts are not public.
DROP POLICY IF EXISTS "Donors can insert leads" ON public.leads;
DROP POLICY IF EXISTS "Donors can insert own referrals" ON public.leads;
CREATE POLICY "Donors can insert leads" ON public.leads FOR INSERT TO authenticated WITH CHECK (
  EXISTS (SELECT 1 FROM public.donor_profiles dp WHERE dp.id = referred_by_donor_id AND dp.user_id = auth.uid())
  AND EXISTS (SELECT 1 FROM public.blood_requests br WHERE br.id = request_id AND br.status IN ('active','escalating'))
  AND length(trim(referred_name)) BETWEEN 2 AND 100
  AND referred_phone ~ '^\+91[6-9][0-9]{9}$'
  AND status = 'pending' AND hospital_notes IS NULL
);
-- Matching RPCs return complete donor rows. Only trigger/service callers need discovery.
REVOKE EXECUTE ON FUNCTION public.find_compatible_donors(public.blood_group,public.rh_factor,numeric,numeric,integer) FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.find_cooldown_donors(public.blood_group,public.rh_factor,numeric,numeric,integer) FROM authenticated;
COMMIT;
