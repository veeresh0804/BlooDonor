-- Definer predicates break the donor/profile/request RLS recursion in 009.
-- They expose only authorization booleans, never complete private rows.
BEGIN;
CREATE FUNCTION public.owns_donor(p_id uuid) RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public, pg_temp AS $$
 SELECT EXISTS (SELECT 1 FROM public.donor_profiles WHERE id = p_id AND user_id = auth.uid())
$$;
CREATE FUNCTION public.owns_request(p_id uuid) RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public, pg_temp AS $$
 SELECT EXISTS (SELECT 1 FROM public.blood_requests br JOIN public.hospitals h ON h.id = br.hospital_id WHERE br.id = p_id AND h.user_id = auth.uid())
$$;
CREATE FUNCTION public.matched_to_request(p_id uuid) RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public, pg_temp AS $$
 SELECT EXISTS (SELECT 1 FROM public.donor_responses dr JOIN public.donor_profiles dp ON dp.id = dr.donor_id WHERE dr.request_id = p_id AND dp.user_id = auth.uid())
$$;
CREATE FUNCTION public.hospital_can_read_donor(p_id uuid) RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public, pg_temp AS $$
 SELECT EXISTS (SELECT 1 FROM public.donor_responses dr JOIN public.blood_requests br ON br.id = dr.request_id JOIN public.hospitals h ON h.id = br.hospital_id WHERE dr.donor_id = p_id AND h.user_id = auth.uid())
$$;
REVOKE ALL ON FUNCTION public.owns_donor(uuid), public.owns_request(uuid), public.matched_to_request(uuid), public.hospital_can_read_donor(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.owns_donor(uuid), public.owns_request(uuid), public.matched_to_request(uuid), public.hospital_can_read_donor(uuid) TO authenticated;
DROP POLICY "Hospitals can read responding donors" ON public.donor_profiles;
CREATE POLICY "Hospitals can read responding donors" ON public.donor_profiles FOR SELECT TO authenticated USING (public.hospital_can_read_donor(id));
DROP POLICY "Donors can read matched requests" ON public.blood_requests;
CREATE POLICY "Donors can read matched requests" ON public.blood_requests FOR SELECT TO authenticated USING (public.matched_to_request(id));
DROP POLICY "Donors can read own responses" ON public.donor_responses;
CREATE POLICY "Donors can read own responses" ON public.donor_responses FOR SELECT TO authenticated USING (public.owns_donor(donor_id) OR public.owns_request(request_id));
COMMIT;
