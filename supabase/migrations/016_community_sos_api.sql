-- Minimal APIs for unassigned community donors. No patient stories or contacts are exposed.
BEGIN;
CREATE FUNCTION public.get_community_sos(p_request_id uuid)
RETURNS TABLE(id uuid,hospital_id uuid,blood_group text,rh_factor text,units integer,urgency text,status text,city text,created_at timestamptz,hospital_name text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=public,pg_temp AS $$
BEGIN
 IF auth.uid() IS NULL OR NOT EXISTS (SELECT 1 FROM public.users u JOIN public.donor_profiles dp ON dp.user_id=u.id WHERE u.id=auth.uid() AND u.role='donor') THEN RAISE EXCEPTION 'donor account required'; END IF;
 RETURN QUERY SELECT br.id,br.hospital_id,br.blood_group::text,br.rh_factor::text,br.units,br.urgency::text,br.status::text,br.city,br.created_at,h.hospital_name
 FROM public.blood_requests br JOIN public.hospitals h ON h.id=br.hospital_id
 WHERE br.id=p_request_id AND br.status IN ('active','escalating') AND h.verified;
END $$;
CREATE FUNCTION public.submit_community_lead(p_request_id uuid,p_name text,p_phone text,p_consent boolean)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
DECLARE donor uuid; result uuid;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'authentication required'; END IF;
 -- Share lock prevents cancellation or verification changes until persistence completes.
 PERFORM 1 FROM public.blood_requests br JOIN public.hospitals h ON h.id=br.hospital_id
 WHERE br.id=p_request_id AND br.status IN ('active','escalating') AND h.verified FOR SHARE OF br,h;
 IF NOT FOUND THEN RAISE EXCEPTION 'active verified request required'; END IF;
 -- Lock donor for distributed serialization of quota and duplicate checks.
 SELECT dp.id INTO donor FROM public.donor_profiles dp JOIN public.users u ON u.id=dp.user_id
 WHERE u.id=auth.uid() AND u.role='donor' FOR UPDATE OF dp;
 IF donor IS NULL THEN RAISE EXCEPTION 'donor account required'; END IF;
 IF p_consent IS DISTINCT FROM true THEN RAISE EXCEPTION 'contact consent required'; END IF;
 IF p_name IS NULL OR length(trim(p_name)) NOT BETWEEN 2 AND 100 OR p_phone IS NULL OR p_phone !~ '^\+91[6-9][0-9]{9}$' THEN RAISE EXCEPTION 'invalid contact'; END IF;
 SELECT l.id INTO result FROM public.leads l WHERE l.request_id=p_request_id AND l.referred_by_donor_id=donor AND l.referred_phone=p_phone LIMIT 1;
 IF result IS NOT NULL THEN RETURN result; END IF;
 IF (SELECT count(*) FROM public.leads WHERE referred_by_donor_id=donor AND created_at >= now()-interval '24 hours') >= 20 THEN RAISE EXCEPTION 'daily referral limit reached'; END IF;
 INSERT INTO public.leads(request_id,referred_by_donor_id,referred_name,referred_phone,status)
 VALUES(p_request_id,donor,trim(p_name),p_phone,'pending') RETURNING leads.id INTO result;
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.get_community_sos(uuid),public.submit_community_lead(uuid,text,text,boolean) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_community_sos(uuid),public.submit_community_lead(uuid,text,text,boolean) TO authenticated;
-- Route referral creation through one consent-aware, bounded server API.
DROP POLICY IF EXISTS "Donors can insert leads" ON public.leads;
REVOKE INSERT ON public.leads FROM authenticated,anon;
COMMIT;
