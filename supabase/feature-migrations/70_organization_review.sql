-- Apply after the Phase A hardening and the organization workspace migrations.
BEGIN;

CREATE SCHEMA organization_review_private;
REVOKE ALL ON SCHEMA organization_review_private FROM PUBLIC, anon, authenticated, service_role;

-- Provision and disable reviewers through the database operator. Application
-- accounts have no privilege to change this roster or to grant themselves access.
CREATE TABLE organization_review_private.reviewers (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  enabled boolean NOT NULL DEFAULT true,
  added_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE organization_review_private.applications (
  kind text NOT NULL CHECK (kind IN ('hospital', 'ngo')),
  organization_id uuid NOT NULL,
  owner_id uuid NOT NULL,
  identity jsonb NOT NULL,
  reference text CHECK (char_length(reference) BETWEEN 3 AND 120),
  status text NOT NULL CHECK (status IN ('pending', 'approved', 'rejected', 'revoked')),
  revision integer NOT NULL CHECK (revision > 0),
  updated_at timestamptz NOT NULL DEFAULT now(),
  decision_note text CHECK (char_length(decision_note) <= 500),
  PRIMARY KEY (kind, organization_id)
);

CREATE TABLE organization_review_private.history (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  kind text NOT NULL,
  organization_id uuid NOT NULL,
  actor_id uuid NOT NULL,
  action text NOT NULL CHECK (action IN ('submitted', 'approved', 'rejected', 'revoked')),
  revision integer NOT NULL,
  identity jsonb NOT NULL,
  reference text CHECK (char_length(reference) BETWEEN 3 AND 120),
  recorded_at timestamptz NOT NULL DEFAULT now(),
  decision_note text CHECK (char_length(decision_note) <= 500),
  UNIQUE (kind, organization_id, revision),
  FOREIGN KEY (kind, organization_id)
    REFERENCES organization_review_private.applications(kind, organization_id)
);

CREATE INDEX organization_review_history_record
  ON organization_review_private.history (kind, organization_id, id DESC);
CREATE INDEX organization_review_pending
  ON organization_review_private.applications (kind, organization_id)
  WHERE status = 'pending';

ALTER TABLE organization_review_private.reviewers ENABLE ROW LEVEL SECURITY;
ALTER TABLE organization_review_private.applications ENABLE ROW LEVEL SECURITY;
ALTER TABLE organization_review_private.history ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON ALL TABLES IN SCHEMA organization_review_private FROM PUBLIC, anon, authenticated, service_role;

-- Review identity is based on the same organization fields for every RPC.
-- Coordinates are intentionally excluded so location updates remain possible.
CREATE VIEW organization_review_private.profiles WITH (security_invoker = true) AS
SELECT 'hospital'::text AS kind, h.id AS organization_id, h.user_id AS owner_id,
       h.hospital_name AS name, h.city, h.address, NULL::text AS registration_no, h.verified,
       jsonb_build_object('name', h.hospital_name, 'city', h.city, 'address', h.address) AS identity
FROM public.hospitals h
UNION ALL
SELECT 'ngo', n.id, n.user_id, n.ngo_name, n.city, NULL::text, n.registration_no, n.verified,
       jsonb_build_object('name', n.ngo_name, 'city', n.city, 'registration_no', n.registration_no)
FROM public.ngos n;
REVOKE ALL ON organization_review_private.profiles FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION organization_review_private.lock_profile(p_kind text, p_organization_id uuid)
RETURNS void LANGUAGE plpgsql
SET search_path = '' AS $$
BEGIN
  IF p_kind = 'hospital' THEN
    PERFORM 1 FROM public.hospitals WHERE id = p_organization_id FOR UPDATE;
  ELSIF p_kind = 'ngo' THEN
    PERFORM 1 FROM public.ngos WHERE id = p_organization_id FOR UPDATE;
  END IF;
END;
$$;

CREATE FUNCTION organization_review_private.keep_verified_identity()
RETURNS trigger LANGUAGE plpgsql
SET search_path = '' AS $$
BEGIN
  IF OLD.verified IS NOT TRUE OR current_user NOT IN ('authenticated', 'anon') THEN
    RETURN NEW;
  END IF;

  IF TG_TABLE_NAME = 'hospitals' THEN
    IF ROW(NEW.hospital_name, NEW.address, NEW.city)
       IS DISTINCT FROM ROW(OLD.hospital_name, OLD.address, OLD.city) THEN
      RAISE EXCEPTION 'Contact your reviewer before changing a verified hospital identity'
        USING ERRCODE = '42501';
    END IF;
  ELSE
    IF ROW(NEW.ngo_name, NEW.registration_no, NEW.city)
       IS DISTINCT FROM ROW(OLD.ngo_name, OLD.registration_no, OLD.city) THEN
      RAISE EXCEPTION 'Contact your reviewer before changing a verified organization identity'
        USING ERRCODE = '42501';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER keep_verified_hospital_identity
BEFORE UPDATE ON public.hospitals
FOR EACH ROW EXECUTE FUNCTION organization_review_private.keep_verified_identity();
CREATE TRIGGER keep_verified_ngo_identity
BEFORE UPDATE ON public.ngos
FOR EACH ROW EXECUTE FUNCTION organization_review_private.keep_verified_identity();

CREATE FUNCTION organization_review_private.has_active_session(p_user_id uuid)
RETURNS boolean LANGUAGE sql STABLE
SET search_path = '' AS $$
  SELECT EXISTS (
    SELECT 1 FROM auth.sessions s
    WHERE s.user_id = p_user_id
      AND s.id = CASE
        WHEN (auth.jwt()->>'session_id') ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
          THEN (auth.jwt()->>'session_id')::uuid
      END
      AND (s.not_after IS NULL OR s.not_after > now())
  );
$$;

CREATE FUNCTION public.can_review_organizations()
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = '' AS $$
  SELECT EXISTS (
    SELECT 1 FROM organization_review_private.reviewers r
    WHERE r.user_id = auth.uid() AND r.enabled
      AND organization_review_private.has_active_session(r.user_id)
  );
$$;

CREATE FUNCTION public.get_my_organization_review(p_kind text, p_organization_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = '' AS $$
DECLARE
  profile organization_review_private.profiles%ROWTYPE;
  application organization_review_private.applications%ROWTYPE;
BEGIN
  SELECT p.* INTO profile
  FROM organization_review_private.profiles p
  JOIN public.users u ON u.id = p.owner_id AND u.role::text = p.kind
  WHERE p.kind = p_kind AND p.organization_id = p_organization_id
    AND p.owner_id = auth.uid();
  IF NOT FOUND THEN RAISE EXCEPTION 'Organization owner required' USING ERRCODE = '42501'; END IF;

  SELECT a.* INTO application FROM organization_review_private.applications a
  WHERE a.kind = p_kind AND a.organization_id = p_organization_id
    AND a.owner_id = profile.owner_id;
  RETURN jsonb_build_object(
    'status', CASE
      WHEN profile.verified IS TRUE THEN 'approved'
      WHEN application.status = 'approved' THEN 'revoked'
      ELSE coalesce(application.status, 'not_submitted')
    END,
    'identity_changed', coalesce(application.status = 'pending'
      AND application.identity IS DISTINCT FROM profile.identity, false),
    'reference', application.reference,
    'decision_note', application.decision_note,
    'updated_at', application.updated_at
  );
END;
$$;

CREATE FUNCTION public.submit_organization_review(
  p_kind text, p_organization_id uuid, p_reference text
)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER
SET search_path = '' AS $$
DECLARE
  actor uuid := auth.uid();
  profile organization_review_private.profiles%ROWTYPE;
  application organization_review_private.applications%ROWTYPE;
  reference text := btrim(p_reference);
  next_revision integer;
BEGIN
  IF actor IS NULL OR NOT EXISTS (
    SELECT 1 FROM organization_review_private.profiles p
    JOIN public.users u ON u.id = p.owner_id AND u.role::text = p.kind
    WHERE p.kind = p_kind AND p.organization_id = p_organization_id AND p.owner_id = actor
  ) THEN RAISE EXCEPTION 'Organization owner required' USING ERRCODE = '42501'; END IF;
  IF reference IS NULL OR char_length(reference) NOT BETWEEN 3 AND 120
      OR reference ~ '[[:cntrl:]]' THEN
    RAISE EXCEPTION 'Enter a registration reference' USING ERRCODE = '22023';
  END IF;
  PERFORM organization_review_private.lock_profile(p_kind, p_organization_id);
  SELECT p.* INTO profile FROM organization_review_private.profiles p
  WHERE p.kind = p_kind AND p.organization_id = p_organization_id AND p.owner_id = actor;
  IF NOT FOUND THEN RAISE EXCEPTION 'Organization owner required' USING ERRCODE = '42501'; END IF;
  IF profile.verified IS TRUE THEN
    RAISE EXCEPTION 'Organization is already verified' USING ERRCODE = '55000';
  END IF;

  SELECT a.* INTO application FROM organization_review_private.applications a
  WHERE a.kind = p_kind AND a.organization_id = p_organization_id FOR UPDATE;
  IF application.status = 'pending' AND application.owner_id = actor
      AND application.identity = profile.identity AND application.reference = reference THEN
    RETURN application.revision;
  END IF;
  IF application.status = 'pending' AND application.updated_at > now() - interval '1 minute' THEN
    RAISE EXCEPTION 'Wait before updating this application' USING ERRCODE = '55000';
  END IF;

  next_revision := coalesce(application.revision, 0) + 1;
  INSERT INTO organization_review_private.applications
    (kind, organization_id, owner_id, identity, reference, status, revision)
  VALUES (p_kind, p_organization_id, actor, profile.identity, reference, 'pending', next_revision)
  ON CONFLICT (kind, organization_id) DO UPDATE SET owner_id = excluded.owner_id,
    identity = excluded.identity, reference = excluded.reference, status = 'pending',
    revision = excluded.revision, updated_at = now(), decision_note = NULL;
  INSERT INTO organization_review_private.history
    (kind, organization_id, actor_id, action, revision, identity, reference)
  VALUES (p_kind, p_organization_id, actor, 'submitted', next_revision,
          profile.identity, reference);
  RETURN next_revision;
END;
$$;

CREATE FUNCTION public.list_organization_reviews(
  p_queue text, p_search text, p_limit integer, p_offset integer
)
RETURNS TABLE (
  kind text, organization_id uuid, name text, city text, address text,
  reference text, revision integer, updated_at timestamptz, identity_changed boolean
) LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = '' AS $$
DECLARE query text := lower(btrim(coalesce(p_search, '')));
BEGIN
  IF NOT public.can_review_organizations() THEN
    RAISE EXCEPTION 'Reviewer access required' USING ERRCODE = '42501';
  END IF;
  IF p_queue IS NULL OR p_queue NOT IN ('pending', 'verified')
      OR char_length(query) > 100 OR coalesce(p_offset, -1) NOT BETWEEN 0 AND 10000 THEN
    RAISE EXCEPTION 'Invalid review filters' USING ERRCODE = '22023';
  END IF;
  RETURN QUERY
  SELECT p.kind, p.organization_id, p.name, p.city, p.address,
         coalesce(a.reference, p.registration_no), coalesce(a.revision, 0),
         a.updated_at, coalesce(a.identity IS DISTINCT FROM p.identity AND a.status = 'pending', false)
  FROM organization_review_private.profiles p
  LEFT JOIN organization_review_private.applications a
    ON a.kind = p.kind AND a.organization_id = p.organization_id
  WHERE p.owner_id <> auth.uid()
    AND (
      (p_queue = 'pending' AND p.verified IS NOT TRUE AND a.status = 'pending'
        AND a.owner_id = p.owner_id)
      OR (p_queue = 'verified' AND p.verified IS TRUE)
    )
    AND (query = '' OR strpos(lower(p.name), query) > 0)
  ORDER BY p.kind, p.name, p.organization_id
  LIMIT least(greatest(coalesce(p_limit, 21), 1), 51) OFFSET p_offset;
END;
$$;

CREATE FUNCTION public.get_organization_review_history(p_kind text, p_organization_id uuid)
RETURNS TABLE (action text, recorded_at timestamptz, decision_note text)
LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = '' AS $$
BEGIN
  IF NOT public.can_review_organizations() OR NOT EXISTS (
    SELECT 1 FROM organization_review_private.profiles p
    WHERE p.kind = p_kind AND p.organization_id = p_organization_id AND p.owner_id <> auth.uid()
  ) THEN RAISE EXCEPTION 'Reviewer access required' USING ERRCODE = '42501'; END IF;

  RETURN QUERY SELECT h.action, h.recorded_at, h.decision_note
  FROM organization_review_private.history h
  WHERE h.kind = p_kind AND h.organization_id = p_organization_id
  ORDER BY h.id DESC LIMIT 20;
END;
$$;

CREATE FUNCTION public.decide_organization_review(
  p_kind text, p_organization_id uuid, p_revision integer, p_decision text, p_note text
)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER
SET search_path = '' AS $$
DECLARE
  actor uuid := auth.uid();
  profile organization_review_private.profiles%ROWTYPE;
  application organization_review_private.applications%ROWTYPE;
  note text := NULLIF(btrim(p_note), '');
  reference text;
  next_revision integer;
  approved boolean;
BEGIN
  -- Permission removal and review writes serialize on the roster row.
  PERFORM 1 FROM organization_review_private.reviewers r
  WHERE r.user_id = actor AND r.enabled
    AND organization_review_private.has_active_session(r.user_id)
  FOR SHARE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Reviewer access required' USING ERRCODE = '42501'; END IF;
  IF p_decision IS NULL OR p_decision NOT IN ('approved', 'rejected', 'revoked')
      OR note IS NULL OR char_length(note) > 500 OR note ~ '[[:cntrl:]]' THEN
    RAISE EXCEPTION 'Provide a decision and a brief review note' USING ERRCODE = '22023';
  END IF;

  PERFORM organization_review_private.lock_profile(p_kind, p_organization_id);
  SELECT p.* INTO profile FROM organization_review_private.profiles p
  WHERE p.kind = p_kind AND p.organization_id = p_organization_id
    AND p.owner_id <> actor;
  IF NOT FOUND THEN RAISE EXCEPTION 'Reviewing your own organization is prohibited' USING ERRCODE = '42501'; END IF;
  SELECT a.* INTO application FROM organization_review_private.applications a
  WHERE a.kind = p_kind AND a.organization_id = p_organization_id FOR UPDATE;
  IF p_revision IS DISTINCT FROM coalesce(application.revision, 0) THEN
    RAISE EXCEPTION 'This review changed. Reload the queue.' USING ERRCODE = '55000';
  END IF;

  approved := p_decision = 'approved';
  IF p_decision = 'revoked' THEN
    IF profile.verified IS NOT TRUE THEN
      RAISE EXCEPTION 'Organization is not verified' USING ERRCODE = '55000';
    END IF;
  ELSIF profile.verified IS TRUE OR application.status IS DISTINCT FROM 'pending'
      OR application.owner_id IS DISTINCT FROM profile.owner_id THEN
    RAISE EXCEPTION 'A current application is required' USING ERRCODE = '55000';
  ELSIF approved AND application.identity IS DISTINCT FROM profile.identity THEN
    RAISE EXCEPTION 'Organization details changed. A new application is required.'
      USING ERRCODE = '55000';
  END IF;

  IF p_decision <> 'rejected' THEN
    IF p_kind = 'hospital' THEN
      UPDATE public.hospitals
      SET verified = approved, verified_at = CASE WHEN approved THEN now() END
      WHERE id = p_organization_id;
    ELSE
      UPDATE public.ngos SET verified = approved WHERE id = p_organization_id;
    END IF;
  END IF;
  next_revision := coalesce(application.revision, 0) + 1;
  IF application.owner_id = profile.owner_id THEN reference := application.reference; END IF;
  INSERT INTO organization_review_private.applications
    (kind, organization_id, owner_id, identity, reference, status, revision, decision_note)
  VALUES (p_kind, p_organization_id, profile.owner_id, profile.identity,
          reference, p_decision, next_revision, note)
  ON CONFLICT (kind, organization_id) DO UPDATE
    SET owner_id = excluded.owner_id, identity = excluded.identity, reference = excluded.reference,
        status = excluded.status, revision = excluded.revision, decision_note = excluded.decision_note,
        updated_at = now();
  INSERT INTO organization_review_private.history
    (kind, organization_id, actor_id, action, revision, identity, reference, decision_note)
  VALUES (p_kind, p_organization_id, actor, p_decision, next_revision,
          profile.identity, reference, note);
  RETURN next_revision;
END;
$$;

REVOKE ALL ON ALL FUNCTIONS IN SCHEMA organization_review_private FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.can_review_organizations(),
  public.get_my_organization_review(text, uuid),
  public.submit_organization_review(text, uuid, text),
  public.list_organization_reviews(text, text, integer, integer),
  public.get_organization_review_history(text, uuid),
  public.decide_organization_review(text, uuid, integer, text, text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.can_review_organizations(),
  public.get_my_organization_review(text, uuid),
  public.submit_organization_review(text, uuid, text),
  public.list_organization_reviews(text, text, integer, integer),
  public.get_organization_review_history(text, uuid),
  public.decide_organization_review(text, uuid, integer, text, text)
  TO authenticated;

COMMIT;
