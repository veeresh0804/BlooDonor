BEGIN;

-- Recipient consent is provisioned by the operator after the recipient opts in.
-- Donors cannot grant consent on a recipient's behalf.
CREATE TABLE bloodonor_records.family_sms_recipients (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  donor_id uuid NOT NULL REFERENCES public.donor_profiles(id) ON DELETE CASCADE,
  destination text NOT NULL CHECK (destination ~ '^[+]91[6-9][0-9]{9}$'),
  consent_recorded_at timestamptz NOT NULL DEFAULT now(),
  consent_expires_at timestamptz NOT NULL,
  revoked_at timestamptz,
  CHECK (consent_expires_at > consent_recorded_at),
  UNIQUE (donor_id, destination)
);
CREATE TABLE bloodonor_records.family_sms_attempts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  response_id uuid NOT NULL UNIQUE REFERENCES public.donor_responses(id) ON DELETE CASCADE,
  donor_id uuid REFERENCES public.donor_profiles(id) ON DELETE SET NULL,
  destination_hash bytea NOT NULL,
  state text NOT NULL DEFAULT 'sending'
    CHECK (state IN ('sending', 'submitted', 'rejected', 'unconfirmed')),
  created_at timestamptz NOT NULL DEFAULT now(),
  settled_at timestamptz,
  provider_message_id text
);
CREATE INDEX family_sms_attempts_donor_recent
  ON bloodonor_records.family_sms_attempts (donor_id, created_at);
CREATE INDEX family_sms_attempts_destination_recent
  ON bloodonor_records.family_sms_attempts (destination_hash, created_at);

ALTER TABLE bloodonor_records.family_sms_recipients ENABLE ROW LEVEL SECURITY;
ALTER TABLE bloodonor_records.family_sms_attempts ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON bloodonor_records.family_sms_recipients, bloodonor_records.family_sms_attempts
  FROM PUBLIC, anon, authenticated;

CREATE FUNCTION bloodonor_records.family_sms_recipient(p_user_id uuid, p_request_id uuid)
RETURNS TABLE (recipient_id uuid, response_id uuid, donor_id uuid, destination text)
LANGUAGE sql
STABLE
SET search_path = ''
AS $$
  SELECT rc.id, dr.id, dp.id, rc.destination
  FROM public.donor_responses dr
  JOIN public.blood_requests br ON br.id = dr.request_id
  JOIN public.donor_profiles dp ON dp.id = dr.donor_id
  JOIN public.users u ON u.id = dp.user_id AND u.role = 'donor'
  JOIN bloodonor_records.family_sms_recipients rc ON rc.donor_id = dp.id
  CROSS JOIN LATERAL (
    SELECT regexp_replace(dp.emergency_contact_phone, '[ ()-]', '', 'g') AS phone
  ) saved
  WHERE u.id = p_user_id AND dr.request_id = p_request_id
    AND br.status IN ('active', 'escalating')
    AND dr.status IN ('accepted', 'on_the_way', 'delayed', 'accident')
    AND rc.revoked_at IS NULL AND rc.consent_expires_at > now()
    AND rc.destination = CASE
      WHEN saved.phone ~ '^[6-9][0-9]{9}$' THEN '+91' || saved.phone
      WHEN saved.phone ~ '^0[6-9][0-9]{9}$' THEN '+91' || substr(saved.phone, 2)
      WHEN saved.phone ~ '^91[6-9][0-9]{9}$' THEN '+' || saved.phone
      ELSE saved.phone
    END;
$$;
REVOKE ALL ON FUNCTION bloodonor_records.family_sms_recipient(uuid, uuid)
  FROM PUBLIC, anon, authenticated;

CREATE FUNCTION public.get_family_sms_status(p_request_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  contact record;
  attempt bloodonor_records.family_sms_attempts%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign-in required' USING ERRCODE = '42501';
  END IF;
  SELECT a.* INTO attempt
  FROM bloodonor_records.family_sms_attempts a
  JOIN public.donor_responses dr ON dr.id = a.response_id
  JOIN public.donor_profiles dp ON dp.id = dr.donor_id
  WHERE dp.user_id = auth.uid() AND dr.request_id = p_request_id
  ORDER BY a.created_at DESC LIMIT 1;
  IF FOUND THEN
    RETURN jsonb_build_object('status', CASE
      WHEN attempt.state = 'sending' AND attempt.created_at < now() - interval '1 minute'
        THEN 'unconfirmed'
      ELSE attempt.state END);
  END IF;
  SELECT * INTO contact FROM bloodonor_records.family_sms_recipient(auth.uid(), p_request_id);
  IF NOT FOUND THEN RETURN jsonb_build_object('status', 'unavailable'); END IF;
  RETURN jsonb_build_object('status', 'ready', 'recipient_id', contact.recipient_id,
                            'last_four', right(contact.destination, 4));
END;
$$;
REVOKE ALL ON FUNCTION public.get_family_sms_status(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_family_sms_status(uuid) TO authenticated;

CREATE FUNCTION public.claim_family_sms(p_user_id uuid, p_request_id uuid, p_recipient_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  contact record;
  fingerprint bytea;
  attempt_id uuid;
BEGIN
  SELECT * INTO contact FROM bloodonor_records.family_sms_recipient(p_user_id, p_request_id);
  IF NOT FOUND OR contact.recipient_id IS DISTINCT FROM p_recipient_id THEN
    RETURN jsonb_build_object('status', 'unavailable');
  END IF;
  fingerprint := sha256(convert_to(contact.destination, 'UTF8'));
  PERFORM pg_advisory_xact_lock(hashtextextended('family-sender:' || contact.donor_id::text, 0));
  PERFORM pg_advisory_xact_lock(hashtextextended('family-destination:' || contact.destination, 0));
  IF EXISTS (
    SELECT 1 FROM bloodonor_records.family_sms_attempts WHERE response_id = contact.response_id
  ) THEN RETURN jsonb_build_object('status', 'already_requested'); END IF;
  IF EXISTS (
    SELECT 1 FROM bloodonor_records.family_sms_attempts
    WHERE destination_hash = fingerprint AND created_at > now() - interval '24 hours'
  ) OR EXISTS (
    SELECT 1 FROM bloodonor_records.family_sms_attempts
    WHERE donor_id = contact.donor_id AND created_at > now() - interval '24 hours'
  ) THEN RETURN jsonb_build_object('status', 'limited'); END IF;

  -- Check saved contact, recipient consent and request state again before claiming.
  INSERT INTO bloodonor_records.family_sms_attempts (response_id, donor_id, destination_hash)
  SELECT rc.response_id, rc.donor_id, fingerprint
  FROM bloodonor_records.family_sms_recipient(p_user_id, p_request_id) rc
  WHERE rc.recipient_id = contact.recipient_id AND rc.response_id = contact.response_id
    AND rc.destination = contact.destination
  ON CONFLICT (response_id) DO NOTHING RETURNING id INTO attempt_id;
  IF attempt_id IS NULL THEN RETURN jsonb_build_object('status', 'unavailable'); END IF;
  RETURN jsonb_build_object('status', 'claimed', 'id', attempt_id, 'destination', contact.destination);
END;
$$;
REVOKE ALL ON FUNCTION public.claim_family_sms(uuid, uuid, uuid)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.claim_family_sms(uuid, uuid, uuid) TO service_role;

CREATE FUNCTION public.settle_family_sms(p_attempt_id uuid, p_state text, p_provider_id text)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF p_state IS NULL OR p_state NOT IN ('submitted', 'rejected', 'unconfirmed')
    OR (p_state = 'submitted' AND (p_provider_id IS NULL OR p_provider_id !~ '^SM[0-9A-Fa-f]{32}$'))
  THEN RAISE EXCEPTION 'Invalid delivery status' USING ERRCODE = '22023'; END IF;
  UPDATE bloodonor_records.family_sms_attempts
  SET state = p_state, provider_message_id = p_provider_id, settled_at = now()
  WHERE id = p_attempt_id AND state = 'sending';
  RETURN FOUND;
END;
$$;
REVOKE ALL ON FUNCTION public.settle_family_sms(uuid, text, text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.settle_family_sms(uuid, text, text) TO service_role;

COMMIT;
