BEGIN;

ALTER TABLE bloodonor_records.family_sms_recipients
  ADD COLUMN recipient_user_id uuid REFERENCES auth.users(id) ON DELETE CASCADE;
CREATE INDEX family_sms_recipients_account
  ON bloodonor_records.family_sms_recipients (recipient_user_id)
  WHERE recipient_user_id IS NOT NULL AND revoked_at IS NULL;

CREATE TABLE bloodonor_records.family_sms_consent_invites (
  donor_id uuid PRIMARY KEY REFERENCES public.donor_profiles(id) ON DELETE CASCADE,
  destination text NOT NULL CHECK (destination ~ '^[+]91[6-9][0-9]{9}$'),
  code_hash bytea NOT NULL UNIQUE,
  created_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL DEFAULT now() + interval '24 hours'
);
ALTER TABLE bloodonor_records.family_sms_consent_invites ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON bloodonor_records.family_sms_consent_invites
  FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION bloodonor_records.normalize_family_sms_phone(p_phone text)
RETURNS text
LANGUAGE sql IMMUTABLE STRICT SET search_path = ''
AS $$
  SELECT CASE
    WHEN v.digits ~ '^[6-9][0-9]{9}$' THEN '+91' || v.digits
    WHEN v.digits ~ '^0[6-9][0-9]{9}$' THEN '+91' || substr(v.digits, 2)
    WHEN v.digits ~ '^91[6-9][0-9]{9}$' THEN '+' || v.digits
    WHEN v.digits ~ '^[+]91[6-9][0-9]{9}$' THEN v.digits
    ELSE NULL
  END
  FROM (SELECT regexp_replace(p_phone, '[ ()-]', '', 'g') AS digits) v;
$$;
REVOKE ALL ON FUNCTION bloodonor_records.normalize_family_sms_phone(text)
  FROM PUBLIC, anon, authenticated, service_role;

-- Recheck the accepting account's current verified phone at delivery time.
-- Existing operator-managed rows continue to use the operator's evidence.
CREATE OR REPLACE FUNCTION bloodonor_records.family_sms_recipient(p_user_id uuid, p_request_id uuid)
RETURNS TABLE (recipient_id uuid, response_id uuid, donor_id uuid, destination text)
LANGUAGE sql STABLE SET search_path = ''
AS $$
  SELECT rc.id, dr.id, dp.id, rc.destination
  FROM public.donor_responses dr
  JOIN public.blood_requests br ON br.id = dr.request_id
  JOIN public.donor_profiles dp ON dp.id = dr.donor_id
  JOIN public.users u ON u.id = dp.user_id AND u.role = 'donor'
  JOIN bloodonor_records.family_sms_recipients rc ON rc.donor_id = dp.id
  LEFT JOIN auth.users recipient ON recipient.id = rc.recipient_user_id
  WHERE u.id = p_user_id AND dr.request_id = p_request_id
    AND br.status IN ('active', 'escalating')
    AND dr.status IN ('accepted', 'on_the_way', 'delayed', 'accident')
    AND rc.revoked_at IS NULL AND rc.consent_expires_at > now()
    AND rc.destination = bloodonor_records.normalize_family_sms_phone(dp.emergency_contact_phone)
    AND (rc.recipient_user_id IS NULL OR (
      recipient.phone_confirmed_at IS NOT NULL
      AND bloodonor_records.normalize_family_sms_phone(recipient.phone) = rc.destination
    ));
$$;

CREATE FUNCTION public.get_emergency_contact_consents()
RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  caller uuid := auth.uid();
  result jsonb;
  inbound jsonb;
BEGIN
  IF caller IS NULL THEN RAISE EXCEPTION 'Sign-in required' USING ERRCODE = '42501'; END IF;
  SELECT jsonb_build_object(
    'last_four', right(contact.destination, 4),
    'consent_id', consent.id,
    'consent_expires_at', consent.consent_expires_at,
    'invite_expires_at', invite.expires_at
  ) INTO result
  FROM public.donor_profiles p
  JOIN public.users u ON u.id = p.user_id AND u.role = 'donor'
  CROSS JOIN LATERAL (
    SELECT bloodonor_records.normalize_family_sms_phone(p.emergency_contact_phone) AS destination
  ) contact
  LEFT JOIN bloodonor_records.family_sms_recipients consent ON consent.donor_id = p.id
    AND consent.destination = contact.destination AND consent.revoked_at IS NULL
    AND consent.consent_expires_at > now()
    AND (consent.recipient_user_id IS NULL OR EXISTS (
      SELECT 1 FROM auth.users a WHERE a.id = consent.recipient_user_id
        AND a.phone_confirmed_at IS NOT NULL
        AND bloodonor_records.normalize_family_sms_phone(a.phone) = consent.destination
    ))
  LEFT JOIN bloodonor_records.family_sms_consent_invites invite ON invite.donor_id = p.id
    AND invite.destination = contact.destination AND invite.expires_at > now()
  WHERE p.user_id = caller;

  SELECT coalesce(jsonb_agg(to_jsonb(item) ORDER BY item.expires_at), '[]'::jsonb)
    INTO inbound
  FROM (
    SELECT rc.id, u.name AS donor_name, rc.consent_expires_at AS expires_at
    FROM bloodonor_records.family_sms_recipients rc
    JOIN public.donor_profiles p ON p.id = rc.donor_id
    JOIN public.users u ON u.id = p.user_id
    WHERE rc.recipient_user_id = caller AND rc.revoked_at IS NULL
      AND rc.consent_expires_at > now()
    ORDER BY rc.consent_expires_at, rc.id
    LIMIT 100
  ) item;
  RETURN jsonb_build_object('my_contact', result, 'accepted_invitations', inbound);
END;
$$;

CREATE FUNCTION public.create_emergency_contact_invite()
RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  donor uuid;
  contact text;
  own_phone text;
  code uuid := gen_random_uuid();
  expiry timestamptz;
BEGIN
  SELECT p.id, bloodonor_records.normalize_family_sms_phone(p.emergency_contact_phone),
         bloodonor_records.normalize_family_sms_phone(a.phone)
  INTO donor, contact, own_phone
  FROM public.donor_profiles p
  JOIN public.users u ON u.id = p.user_id AND u.role = 'donor'
  JOIN auth.users a ON a.id = u.id AND a.phone_confirmed_at IS NOT NULL
  WHERE p.user_id = auth.uid()
  FOR UPDATE OF p;
  IF donor IS NULL OR contact IS NULL OR own_phone IS NULL OR contact = own_phone THEN
    RAISE EXCEPTION 'Save a valid separate emergency contact first' USING ERRCODE = '22023';
  END IF;
  IF EXISTS (SELECT 1 FROM bloodonor_records.family_sms_consent_invites i
    WHERE i.donor_id = donor AND i.created_at > now() - interval '15 seconds') THEN
    RAISE EXCEPTION 'Wait before replacing this invitation' USING ERRCODE = '22023';
  END IF;
  INSERT INTO bloodonor_records.family_sms_consent_invites (donor_id, destination, code_hash)
  VALUES (donor, contact, sha256(convert_to(code::text, 'UTF8')))
  ON CONFLICT (donor_id) DO UPDATE SET destination = excluded.destination,
    code_hash = excluded.code_hash, expires_at = excluded.expires_at, created_at = excluded.created_at
  RETURNING expires_at INTO expiry;
  RETURN jsonb_build_object('code', code, 'expires_at', expiry);
END;
$$;

CREATE FUNCTION bloodonor_records.emergency_contact_invite_for_caller(p_code uuid)
RETURNS TABLE (donor_id uuid, donor_name text, destination text, expires_at timestamptz)
LANGUAGE sql STABLE SET search_path = ''
AS $$
  SELECT i.donor_id, u.name, i.destination, i.expires_at
  FROM bloodonor_records.family_sms_consent_invites i
  JOIN public.donor_profiles p ON p.id = i.donor_id
  JOIN public.users u ON u.id = p.user_id AND u.role = 'donor'
  JOIN auth.users a ON a.id = auth.uid() AND a.phone_confirmed_at IS NOT NULL
  WHERE i.code_hash = sha256(convert_to(p_code::text, 'UTF8'))
    AND i.expires_at > now() AND p.user_id <> a.id
    AND i.destination = bloodonor_records.normalize_family_sms_phone(a.phone)
    AND i.destination = bloodonor_records.normalize_family_sms_phone(p.emergency_contact_phone);
$$;
REVOKE ALL ON FUNCTION bloodonor_records.emergency_contact_invite_for_caller(uuid)
  FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION public.preview_emergency_contact_invite(p_code uuid)
RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $$
  SELECT jsonb_build_object('donor_name', i.donor_name, 'expires_at', i.expires_at)
  FROM bloodonor_records.emergency_contact_invite_for_caller(p_code) i;
$$;

CREATE FUNCTION public.accept_emergency_contact_invite(p_code uuid)
RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  contact record;
  accepted uuid;
BEGIN
  SELECT * INTO contact FROM bloodonor_records.emergency_contact_invite_for_caller(p_code);
  IF NOT FOUND THEN RETURN false; END IF;
  -- Serialize with profile edits and invite creation before consuming the code.
  PERFORM 1 FROM public.donor_profiles p
  WHERE p.id = contact.donor_id
    AND bloodonor_records.normalize_family_sms_phone(p.emergency_contact_phone) = contact.destination
  FOR UPDATE;
  IF NOT FOUND THEN RETURN false; END IF;
  PERFORM 1 FROM auth.users a
  WHERE a.id = auth.uid() AND a.phone_confirmed_at IS NOT NULL
    AND bloodonor_records.normalize_family_sms_phone(a.phone) = contact.destination;
  IF NOT FOUND THEN RETURN false; END IF;
  -- Consume the code before granting consent. Concurrent claims can only
  -- delete one invitation. Any failed consent write rolls the deletion back.
  DELETE FROM bloodonor_records.family_sms_consent_invites i
  WHERE i.donor_id = contact.donor_id AND i.expires_at > now()
    AND i.code_hash = sha256(convert_to(p_code::text, 'UTF8'))
  RETURNING i.donor_id INTO accepted;
  IF accepted IS NULL THEN RETURN false; END IF;
  INSERT INTO bloodonor_records.family_sms_recipients (
    donor_id, destination, recipient_user_id, consent_expires_at
  ) VALUES (accepted, contact.destination, auth.uid(), now() + interval '180 days')
  ON CONFLICT (donor_id, destination) DO UPDATE
    SET recipient_user_id = excluded.recipient_user_id,
        consent_recorded_at = excluded.consent_recorded_at,
        consent_expires_at = excluded.consent_expires_at,
        revoked_at = NULL;
  RETURN true;
END;
$$;

CREATE FUNCTION public.revoke_emergency_contact_consent(p_consent_id uuid)
RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
  IF auth.uid() IS NULL THEN RETURN false; END IF;
  UPDATE bloodonor_records.family_sms_recipients rc
  SET revoked_at = now()
  WHERE rc.id = p_consent_id AND rc.revoked_at IS NULL
    AND (rc.recipient_user_id = auth.uid() OR EXISTS (
      SELECT 1 FROM public.donor_profiles p WHERE p.id = rc.donor_id AND p.user_id = auth.uid()
    ));
  RETURN FOUND;
END;
$$;

CREATE FUNCTION public.cancel_emergency_contact_invite()
RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
BEGIN
  DELETE FROM bloodonor_records.family_sms_consent_invites i
  USING public.donor_profiles p
  WHERE i.donor_id = p.id AND p.user_id = auth.uid();
  RETURN FOUND;
END;
$$;

REVOKE ALL ON FUNCTION public.get_emergency_contact_consents(),
  public.create_emergency_contact_invite(), public.preview_emergency_contact_invite(uuid),
  public.accept_emergency_contact_invite(uuid), public.revoke_emergency_contact_consent(uuid),
  public.cancel_emergency_contact_invite() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_emergency_contact_consents(),
  public.create_emergency_contact_invite(), public.preview_emergency_contact_invite(uuid),
  public.accept_emergency_contact_invite(uuid), public.revoke_emergency_contact_consent(uuid),
  public.cancel_emergency_contact_invite() TO authenticated;

COMMIT;
