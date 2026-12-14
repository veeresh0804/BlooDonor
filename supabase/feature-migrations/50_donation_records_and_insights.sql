BEGIN;

-- Attribute old ratings to the completed response only when unambiguous.
WITH completed AS (
  SELECT r.id AS rating_id, dr.id AS response_id,
         count(*) OVER (PARTITION BY r.id) AS match_count
  FROM public.donor_ratings r
  JOIN public.donor_responses dr
    ON dr.request_id = r.request_id AND dr.donor_id = r.donor_id
  JOIN public.blood_requests br
    ON br.id = dr.request_id AND br.hospital_id = r.hospital_id
  WHERE r.donor_response_id IS NULL AND dr.status = 'donated'
)
UPDATE public.donor_ratings r
SET donor_response_id = completed.response_id
FROM completed
WHERE r.id = completed.rating_id AND completed.match_count = 1;

-- If historical duplicates exist, stop before changing any data or rules.
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.donor_ratings
    WHERE donor_response_id IS NOT NULL
    GROUP BY donor_response_id HAVING count(*) > 1
  ) THEN
    RAISE EXCEPTION 'Existing duplicate ratings require reconciliation';
  END IF;
END;
$$;

CREATE UNIQUE INDEX donor_ratings_one_per_response
  ON public.donor_ratings (donor_response_id);

CREATE SCHEMA IF NOT EXISTS bloodonor_records;
REVOKE ALL ON SCHEMA bloodonor_records FROM PUBLIC, anon, authenticated;

CREATE FUNCTION bloodonor_records.guard_hospital_rating()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_response_id uuid;
BEGIN
  SELECT dr.id INTO STRICT v_response_id
  FROM public.donor_responses dr
  JOIN public.blood_requests br ON br.id = dr.request_id
  JOIN public.hospitals h ON h.id = br.hospital_id
  WHERE dr.request_id = NEW.request_id AND dr.donor_id = NEW.donor_id
    AND h.id = NEW.hospital_id AND h.user_id = auth.uid() AND h.verified
    AND dr.status = 'donated' AND dr.donated_at IS NOT NULL
    AND EXISTS (
      SELECT 1 FROM public.donation_certificates dc
      WHERE dc.donor_response_id = dr.id
        AND dc.donor_id = dr.donor_id AND dc.hospital_id = h.id
    );
  IF NEW.donor_response_id IS NOT NULL AND NEW.donor_response_id <> v_response_id THEN
    RAISE EXCEPTION 'Rating response mismatch' USING ERRCODE = '22023';
  END IF;
  IF NEW.rating_score IS NULL OR
     (NEW.stars IS NOT NULL AND NEW.rating_score <> NEW.stars) OR
     length(NEW.comment) > 1000 THEN
    RAISE EXCEPTION 'Invalid rating' USING ERRCODE = '22023';
  END IF;
  NEW.donor_response_id := v_response_id;
  NEW.stars := NEW.rating_score;
  NEW.created_at := pg_catalog.now();
  RETURN NEW;
EXCEPTION
  WHEN no_data_found OR too_many_rows THEN
    RAISE EXCEPTION 'A completed donation at your verified hospital is required'
      USING ERRCODE = '42501';
END;
$$;
REVOKE ALL ON FUNCTION bloodonor_records.guard_hospital_rating()
  FROM PUBLIC, anon, authenticated;
CREATE TRIGGER guard_hospital_rating
  BEFORE INSERT ON public.donor_ratings
  FOR EACH ROW EXECUTE FUNCTION bloodonor_records.guard_hospital_rating();

CREATE INDEX IF NOT EXISTS feature_insights_hospital_created
  ON public.blood_requests (hospital_id, created_at);

CREATE FUNCTION public.get_hospital_insights(p_hospital_id uuid, p_days integer)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  v_result jsonb;
BEGIN
  IF p_days IS NULL OR p_days NOT IN (30, 90, 365) THEN
    RAISE EXCEPTION 'Choose a supported insights period' USING ERRCODE = '22023';
  END IF;
  IF auth.uid() IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.hospitals h
    WHERE h.id = p_hospital_id AND h.user_id = auth.uid()
  ) THEN
    RAISE EXCEPTION 'Hospital access required' USING ERRCODE = '42501';
  END IF;

  WITH requests AS MATERIALIZED (
    SELECT br.status, br.blood_group, br.rh_factor, br.units_fulfilled
    FROM public.blood_requests br
    WHERE br.hospital_id = p_hospital_id
      AND br.created_at >= pg_catalog.now() - pg_catalog.make_interval(days => p_days)
  ), groups AS (
    SELECT upper(blood_group::text) ||
      CASE WHEN rh_factor = 'positive' THEN '+' ELSE '-' END AS label,
      count(*) AS request_count
    FROM requests
    GROUP BY blood_group, rh_factor
  )
  SELECT jsonb_build_object(
    'total', count(*),
    'fulfilled', count(*) FILTER (WHERE status = 'fulfilled'),
    'open', count(*) FILTER (WHERE status IN ('active', 'escalating')),
    'cancelled', count(*) FILTER (WHERE status = 'cancelled'),
    'units_recorded', coalesce(sum(units_fulfilled), 0),
    'groups', coalesce((SELECT jsonb_object_agg(label, request_count) FROM groups), '{}'::jsonb)
  ) INTO v_result
  FROM requests;
  RETURN v_result;
END;
$$;
REVOKE ALL ON FUNCTION public.get_hospital_insights(uuid, integer)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_hospital_insights(uuid, integer) TO authenticated;

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES ('donation-certificate-pdfs', 'donation-certificate-pdfs', false, 1048576,
        ARRAY['application/pdf'])
ON CONFLICT (id) DO UPDATE
SET public = false,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

CREATE POLICY "Donors can sign their own certificate PDFs" ON storage.objects
  FOR SELECT TO authenticated
  USING (
    bucket_id = 'donation-certificate-pdfs'
    AND (storage.foldername(name))[1] = (SELECT auth.uid())::text
  );

-- Existing policies on other Storage buckets must not widen this one.
CREATE POLICY "Certificate PDF reads require the owner" ON storage.objects
  AS RESTRICTIVE FOR SELECT TO anon, authenticated
  USING (
    bucket_id <> 'donation-certificate-pdfs'
    OR (storage.foldername(name))[1] = (SELECT auth.uid())::text
  );
CREATE POLICY "Certificate PDF inserts are server only" ON storage.objects
  AS RESTRICTIVE FOR INSERT TO anon, authenticated
  WITH CHECK (bucket_id <> 'donation-certificate-pdfs');
CREATE POLICY "Certificate PDF updates are server only" ON storage.objects
  AS RESTRICTIVE FOR UPDATE TO anon, authenticated
  USING (bucket_id <> 'donation-certificate-pdfs')
  WITH CHECK (bucket_id <> 'donation-certificate-pdfs');
CREATE POLICY "Certificate PDF deletes are server only" ON storage.objects
  AS RESTRICTIVE FOR DELETE TO anon, authenticated
  USING (bucket_id <> 'donation-certificate-pdfs');

COMMIT;
