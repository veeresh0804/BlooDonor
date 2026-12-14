-- Narrow hospital projection and serialized non-stealable device token registration.
BEGIN;
CREATE FUNCTION public.get_hospital_donor_summaries(p_request_id uuid)
RETURNS TABLE(donor_id uuid,blood_group text,rh_factor text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=public,pg_temp AS $$
BEGIN
 IF auth.uid() IS NULL OR NOT public.owns_request(p_request_id) THEN RAISE EXCEPTION 'request owner required'; END IF;
 RETURN QUERY SELECT DISTINCT dp.id,dp.blood_group::text,dp.rh_factor::text
 FROM public.donor_profiles dp JOIN public.donor_responses dr ON dr.donor_id=dp.id WHERE dr.request_id=p_request_id;
END $$;
DROP POLICY "Hospitals can read responding donors" ON public.donor_profiles;
CREATE FUNCTION public.register_device_token(p_token text) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'authentication required'; END IF;
 IF p_token IS NULL OR length(p_token) NOT BETWEEN 16 AND 4096 OR p_token ~ '[[:space:]]' THEN RAISE EXCEPTION 'invalid device token'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended(p_token,0));
 IF EXISTS (SELECT 1 FROM public.users WHERE fcm_token=p_token AND id<>auth.uid()) THEN RAISE EXCEPTION 'device token belongs to another account; sign out previous account first'; END IF;
 UPDATE public.users SET fcm_token=p_token WHERE id=auth.uid();
 IF NOT FOUND THEN RAISE EXCEPTION 'account profile required'; END IF;
END $$;
CREATE FUNCTION public.revoke_device_token() RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'authentication required'; END IF;
 UPDATE public.users SET fcm_token=NULL WHERE id=auth.uid();
END $$;
CREATE FUNCTION public.guard_device_token() RETURNS trigger
LANGUAGE plpgsql SET search_path=public,pg_temp AS $$
BEGIN
 IF current_user IN ('authenticated','anon') AND
 ((TG_OP='INSERT' AND NEW.fcm_token IS NOT NULL) OR (TG_OP='UPDATE' AND NEW.fcm_token IS DISTINCT FROM OLD.fcm_token)) THEN RAISE EXCEPTION 'use device token RPC'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER guard_device_token BEFORE INSERT OR UPDATE ON public.users FOR EACH ROW EXECUTE FUNCTION public.guard_device_token();
REVOKE ALL ON FUNCTION public.guard_device_token() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.get_hospital_donor_summaries(uuid),public.register_device_token(text),public.revoke_device_token() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_hospital_donor_summaries(uuid),public.register_device_token(text),public.revoke_device_token() TO authenticated;
COMMIT;
