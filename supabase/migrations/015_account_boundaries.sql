-- Bind account identity and profile type to verified Auth claims and immutable role.
BEGIN;
CREATE FUNCTION public.guard_account_boundaries() RETURNS trigger
LANGUAGE plpgsql SET search_path = public, pg_temp AS $$
DECLARE expected_role public.user_role; claim_phone text;
BEGIN
  IF current_user NOT IN ('authenticated','anon') THEN RETURN NEW; END IF;
  IF TG_TABLE_NAME = 'users' THEN
    claim_phone := auth.jwt()->>'phone';
    IF claim_phone IS NULL OR ltrim(claim_phone,'+') !~ '^91[6-9][0-9]{9}$'
       OR NEW.phone IS DISTINCT FROM ('+' || ltrim(claim_phone,'+')) THEN
      RAISE EXCEPTION 'profile phone must match verified Indian Auth phone';
    END IF;
    IF NEW.id IS DISTINCT FROM auth.uid() THEN RAISE EXCEPTION 'account identity mismatch'; END IF;
  ELSIF TG_TABLE_NAME IN ('hospitals','donor_profiles','ngos') THEN
    expected_role := CASE TG_TABLE_NAME WHEN 'hospitals' THEN 'hospital'::public.user_role WHEN 'donor_profiles' THEN 'donor'::public.user_role ELSE 'ngo'::public.user_role END;
    IF NOT EXISTS (SELECT 1 FROM public.users WHERE id = auth.uid() AND role = expected_role)
       OR NEW.user_id IS DISTINCT FROM auth.uid() THEN RAISE EXCEPTION 'profile must match account role'; END IF;
    IF TG_OP = 'UPDATE' AND (NEW.user_id IS DISTINCT FROM OLD.user_id OR NEW.id IS DISTINCT FROM OLD.id) THEN RAISE EXCEPTION 'profile identity is immutable'; END IF;
    IF TG_TABLE_NAME = 'ngos' THEN
      IF (TG_OP = 'INSERT' AND COALESCE(NEW.verified,false)) OR
         (TG_OP = 'UPDATE' AND NEW.verified IS DISTINCT FROM OLD.verified) THEN RAISE EXCEPTION 'verification is server managed'; END IF;
    END IF;
  ELSIF TG_TABLE_NAME = 'leads' AND TG_OP = 'UPDATE' THEN
    -- Owning hospitals can update only workflow status and notes, never move PII.
    IF (to_jsonb(NEW) - ARRAY['status','hospital_notes']) IS DISTINCT FROM
       (to_jsonb(OLD) - ARRAY['status','hospital_notes']) THEN
      RAISE EXCEPTION 'lead referral fields are immutable';
    END IF;
    IF length(COALESCE(NEW.hospital_notes,'')) > 2000 THEN RAISE EXCEPTION 'notes are too long'; END IF;
  END IF;
  RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION public.guard_account_boundaries() FROM PUBLIC;
DO $$ DECLARE t text; BEGIN
 FOREACH t IN ARRAY ARRAY['users','hospitals','donor_profiles','ngos','leads'] LOOP
  EXECUTE format('CREATE TRIGGER guard_account_boundaries BEFORE INSERT OR UPDATE ON public.%I FOR EACH ROW EXECUTE FUNCTION public.guard_account_boundaries()',t);
 END LOOP;
END $$;
COMMIT;
