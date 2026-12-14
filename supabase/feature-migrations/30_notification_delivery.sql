-- Apply after the matching migration in a reviewed rollout. This migration
-- stores push work locally. It does not configure a worker or enable delivery.
BEGIN;

CREATE SCHEMA notification_private;
REVOKE ALL ON SCHEMA notification_private FROM PUBLIC, anon, authenticated, service_role;

CREATE TABLE notification_private.installations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  key_hash bytea NOT NULL UNIQUE,
  user_id uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  session_id uuid NOT NULL,
  token text NOT NULL UNIQUE,
  community_sos boolean NOT NULL DEFAULT false,
  registered_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL
);
CREATE INDEX notification_installations_user_idx
  ON notification_private.installations (user_id);
CREATE INDEX notification_installations_expiry_idx
  ON notification_private.installations (expires_at);

CREATE TABLE notification_private.events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  kind text NOT NULL CHECK (kind IN ('emergency', 'override', 'community', 'resolved')),
  request_id uuid NOT NULL REFERENCES public.blood_requests(id) ON DELETE CASCADE,
  donor_id uuid REFERENCES public.donor_profiles(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL,
  fanout_at timestamptz NOT NULL DEFAULT now(),
  fanout_cursor uuid,
  fanout_complete boolean NOT NULL DEFAULT false,
  UNIQUE NULLS NOT DISTINCT (request_id, kind, donor_id),
  CHECK ((kind IN ('emergency', 'override')) = (donor_id IS NOT NULL))
);
CREATE INDEX notification_events_fanout_idx
  ON notification_private.events (fanout_at, id) WHERE NOT fanout_complete;
CREATE INDEX notification_events_donor_idx ON notification_private.events (donor_id);
CREATE INDEX notification_events_expiry_idx ON notification_private.events (expires_at);

CREATE TABLE notification_private.deliveries (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  event_id uuid NOT NULL REFERENCES notification_private.events(id) ON DELETE CASCADE,
  installation_id uuid NOT NULL REFERENCES notification_private.installations(id) ON DELETE CASCADE,
  recipient_id uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  available_at timestamptz NOT NULL DEFAULT now(),
  attempts integer NOT NULL DEFAULT 0,
  lease_id uuid,
  outcome text NOT NULL DEFAULT 'pending'
    CHECK (outcome IN ('pending', 'sent', 'failed', 'skipped')),
  UNIQUE (event_id, installation_id)
);
CREATE INDEX notification_deliveries_ready_idx
  ON notification_private.deliveries (available_at, id) WHERE outcome = 'pending';
CREATE INDEX notification_deliveries_installation_idx
  ON notification_private.deliveries (installation_id);
CREATE INDEX notification_deliveries_recipient_idx
  ON notification_private.deliveries (recipient_id);

ALTER TABLE notification_private.installations ENABLE ROW LEVEL SECURITY;
ALTER TABLE notification_private.events ENABLE ROW LEVEL SECURITY;
ALTER TABLE notification_private.deliveries ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON ALL TABLES IN SCHEMA notification_private
  FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION notification_private.installation_hash(p_key text) RETURNS bytea
LANGUAGE plpgsql IMMUTABLE SET search_path = '' AS $$
BEGIN
  IF p_key IS NULL OR p_key !~ '^[0-9a-f]{64}$' THEN
    RAISE EXCEPTION 'invalid installation key' USING ERRCODE = '22023';
  END IF;
  RETURN sha256(convert_to(p_key, 'UTF8'));
END;
$$;

CREATE FUNCTION notification_private.active_session(p_user uuid, p_session uuid) RETURNS boolean
LANGUAGE sql STABLE SET search_path = '' AS $$
  SELECT EXISTS (
    SELECT 1 FROM auth.sessions s
    WHERE s.user_id = p_user AND s.id = p_session
      AND (s.not_after IS NULL OR s.not_after > now())
  );
$$;

CREATE FUNCTION notification_private.current_session() RETURNS uuid
LANGUAGE sql STABLE SET search_path = '' AS $$
  SELECT CASE
    WHEN (auth.jwt()->>'session_id') ~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
    THEN (auth.jwt()->>'session_id')::uuid
  END;
$$;

CREATE FUNCTION public.register_notification_installation(p_key text, p_token text) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  actor uuid := auth.uid();
  session uuid := notification_private.current_session();
  install_hash bytea;
  old_registration notification_private.installations;
BEGIN
  IF actor IS NULL OR NOT notification_private.active_session(actor, session) THEN
    RAISE EXCEPTION 'active session required' USING ERRCODE = '42501';
  END IF;
  IF p_token IS NULL OR length(p_token) NOT BETWEEN 16 AND 2048 OR p_token ~ '[^!-~]' THEN
    RAISE EXCEPTION 'invalid device token' USING ERRCODE = '22023';
  END IF;

  install_hash := notification_private.installation_hash(p_key);
  -- Serialize account device limits and changes to this installation. The
  -- unique token constraint prevents a token being registered to two keys.
  PERFORM 1 FROM public.users u WHERE u.id = actor FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'account profile required'; END IF;
  PERFORM pg_advisory_xact_lock(hashtextextended(encode(install_hash, 'hex'), 30));
  SELECT i.* INTO old_registration FROM notification_private.installations i
  WHERE i.key_hash = install_hash FOR UPDATE;

  IF old_registration.id IS NOT NULL AND old_registration.expires_at > now()
      AND notification_private.active_session(old_registration.user_id, old_registration.session_id) THEN
    IF old_registration.user_id <> actor THEN
      RAISE EXCEPTION 'sign out the previous account on this installation first' USING ERRCODE = '42501';
    END IF;
  ELSE
    IF (SELECT count(*) FROM notification_private.installations i
        WHERE i.user_id = actor AND i.expires_at > now()
          AND notification_private.active_session(i.user_id, i.session_id)) >= 10 THEN
      RAISE EXCEPTION 'active installation limit reached';
    END IF;
  END IF;

  INSERT INTO notification_private.installations (key_hash, user_id, session_id, token, expires_at)
  VALUES (install_hash, actor, session, p_token, now() + interval '30 days')
  ON CONFLICT (key_hash) DO UPDATE SET
    user_id = EXCLUDED.user_id,
    session_id = EXCLUDED.session_id,
    token = EXCLUDED.token,
    expires_at = EXCLUDED.expires_at,
    registered_at = CASE
      WHEN installations.user_id = EXCLUDED.user_id THEN installations.registered_at
      ELSE EXCLUDED.registered_at
    END,
    community_sos = CASE
      WHEN installations.user_id = EXCLUDED.user_id THEN installations.community_sos
      ELSE false
    END;
EXCEPTION WHEN unique_violation THEN
  RAISE EXCEPTION 'device token is registered to another installation' USING ERRCODE = '23505';
END;
$$;

CREATE FUNCTION public.revoke_notification_installation(p_key text) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'authentication required' USING ERRCODE = '42501';
  END IF;
  DELETE FROM notification_private.installations i
  WHERE i.key_hash = notification_private.installation_hash(p_key) AND i.user_id = auth.uid();
END;
$$;

-- Recovery path for logout if local installation preferences were cleared.
-- Scope it to the authenticated JWT session; callers cannot revoke another
-- account's installations or choose a token/session identifier.
CREATE FUNCTION public.revoke_current_notification_installations() RETURNS integer
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  actor uuid := auth.uid();
  session uuid := notification_private.current_session();
  removed integer;
BEGIN
  IF actor IS NULL OR NOT notification_private.active_session(actor, session) THEN
    RAISE EXCEPTION 'active session required' USING ERRCODE = '42501';
  END IF;
  DELETE FROM notification_private.installations i
  WHERE i.user_id = actor AND i.session_id = session;
  GET DIAGNOSTICS removed = ROW_COUNT;
  RETURN removed;
END;
$$;

CREATE FUNCTION public.notification_installation_settings(p_key text) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  actor uuid := auth.uid();
  session uuid := notification_private.current_session();
  community_enabled boolean;
BEGIN
  IF actor IS NULL OR NOT notification_private.active_session(actor, session) THEN
    RAISE EXCEPTION 'active session required' USING ERRCODE = '42501';
  END IF;
  SELECT i.community_sos INTO community_enabled FROM notification_private.installations i
  WHERE i.key_hash = notification_private.installation_hash(p_key) AND i.user_id = actor
    AND i.session_id = session AND i.expires_at > now();
  RETURN jsonb_build_object(
    'registered', FOUND,
    'community_sos', COALESCE(community_enabled, false)
  );
END;
$$;

CREATE FUNCTION public.set_installation_community_sos(p_key text, p_enabled boolean) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  actor uuid := auth.uid();
  session uuid := notification_private.current_session();
  saved boolean;
BEGIN
  IF actor IS NULL OR NOT notification_private.active_session(actor, session)
      OR NOT EXISTS (SELECT 1 FROM public.users u WHERE u.id = actor AND u.role = 'donor')
      OR p_enabled IS NULL THEN
    RAISE EXCEPTION 'active donor session required' USING ERRCODE = '42501';
  END IF;
  UPDATE notification_private.installations i SET community_sos = p_enabled
  WHERE i.key_hash = notification_private.installation_hash(p_key) AND i.user_id = actor
    AND i.session_id = session AND i.expires_at > now()
  RETURNING i.community_sos INTO saved;
  IF NOT FOUND THEN RAISE EXCEPTION 'device registration required'; END IF;
  RETURN saved;
END;
$$;

CREATE FUNCTION notification_private.enqueue_event(p_kind text, p_request_id uuid, p_donor_id uuid DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SET search_path = '' AS $$
BEGIN
  INSERT INTO notification_private.events (kind, request_id, donor_id, expires_at)
  VALUES (p_kind, p_request_id, p_donor_id,
    now() + CASE WHEN p_kind = 'resolved' THEN interval '1 hour' ELSE interval '30 minutes' END)
  ON CONFLICT (request_id, kind, donor_id) DO NOTHING;
END;
$$;

CREATE FUNCTION notification_private.enqueue_response() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NEW.status = 'notified' AND NEW.request_id IS NOT NULL AND NEW.donor_id IS NOT NULL THEN
    PERFORM notification_private.enqueue_event(
      CASE WHEN NEW.is_cooldown_override THEN 'override' ELSE 'emergency' END,
      NEW.request_id, NEW.donor_id
    );
  END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER enqueue_donor_push AFTER INSERT ON public.donor_responses
FOR EACH ROW EXECUTE FUNCTION notification_private.enqueue_response();

CREATE OR REPLACE FUNCTION public.notify_request_resolved() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  PERFORM notification_private.enqueue_event('resolved', NEW.id);
  RETURN NEW;
END;
$$;

-- The legacy Edge routes only accept already-recorded trigger events. A
-- caller cannot create a new Community SOS audience by supplying a request ID.
CREATE FUNCTION public.notification_event_exists(p_kind text, p_request_id uuid, p_donor_id uuid DEFAULT NULL)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (
    SELECT 1 FROM notification_private.events e
    WHERE e.kind = p_kind AND e.request_id = p_request_id
      AND e.donor_id IS NOT DISTINCT FROM p_donor_id AND e.expires_at > now()
  );
$$;

-- Push access is more restrictive than opening a referral link. A donor
-- must opt in on this installation, be available and have a saved radius
-- that covers the request coordinates in the same city.
CREATE FUNCTION notification_private.eligible_installations(
  p_kind text, p_request_id uuid, p_donor_id uuid, p_after uuid, p_installation uuid, p_before timestamptz
)
RETURNS TABLE (installation_id uuid, recipient_id uuid, device_token text)
LANGUAGE sql STABLE SET search_path = '' AS $$
  SELECT i.id, i.user_id, i.token
  FROM notification_private.installations i
  JOIN public.users u ON u.id = i.user_id AND u.role = 'donor'
  JOIN public.donor_profiles dp ON dp.user_id = u.id
  JOIN public.blood_requests br ON br.id = p_request_id
  JOIN public.hospitals h ON h.id = br.hospital_id
  LEFT JOIN public.donor_responses dr ON dr.request_id = br.id AND dr.donor_id = dp.id
  WHERE (p_after IS NULL OR i.id > p_after)
    AND (p_installation IS NULL OR i.id = p_installation)
    AND i.registered_at <= p_before AND i.expires_at > now()
    AND notification_private.active_session(i.user_id, i.session_id)
    AND (
      (p_kind = 'resolved' AND br.status IN ('fulfilled', 'cancelled')
        AND dr.status IN ('notified', 'accepted', 'on_the_way', 'delayed', 'arrived', 'confirmed'))
      OR (p_kind <> 'resolved' AND br.status IN ('active', 'escalating')
        AND br.units > COALESCE(br.units_fulfilled, 0)
        AND h.verified IS TRUE AND dp.availability IS TRUE AND dp.dnd_mode IS FALSE
        AND dp.matching_location_confirmed IS TRUE
        AND matching_private.within_donor_radius(dp.lat, dp.lng, dp.radius_km, br.lat, br.lng)
        AND (
          (p_kind IN ('emergency', 'override') AND dp.id = p_donor_id AND dr.status = 'notified'
            AND COALESCE(dr.is_cooldown_override, false) = (p_kind = 'override')
            AND (p_kind = 'override' OR dp.cooldown_end_date <= CURRENT_DATE
              OR (dp.cooldown_end_date IS NULL AND dp.cooldown_active IS FALSE)))
          OR (p_kind = 'community' AND i.community_sos AND dr.id IS NULL
            AND NULLIF(lower(btrim(dp.city)), '') = NULLIF(lower(btrim(br.city)), ''))
        )
      )
    );
$$;

CREATE FUNCTION notification_private.prune() RETURNS void
LANGUAGE plpgsql SET search_path = '' AS $$
BEGIN
  -- Retain delivery outcomes for a limited period and clean up in small batches.
  WITH expired AS (
    SELECT e.id FROM notification_private.events e
    WHERE e.expires_at < now() - interval '7 days'
    ORDER BY e.expires_at LIMIT 50 FOR UPDATE SKIP LOCKED
  )
  DELETE FROM notification_private.events e USING expired x WHERE e.id = x.id;

  WITH expired AS (
    SELECT i.id FROM notification_private.installations i
    WHERE i.expires_at <= now()
    ORDER BY i.expires_at LIMIT 50 FOR UPDATE SKIP LOCKED
  )
  DELETE FROM notification_private.installations i USING expired x WHERE i.id = x.id;

  WITH finished AS (
    SELECT d.id, e.expires_at <= now() AS expired
    FROM notification_private.deliveries d
    JOIN notification_private.events e ON e.id = d.event_id
    WHERE d.outcome = 'pending' AND d.available_at <= now()
      AND (d.attempts >= 5 OR e.expires_at <= now())
    ORDER BY d.available_at LIMIT 100 FOR UPDATE OF d SKIP LOCKED
  )
  UPDATE notification_private.deliveries d SET
    outcome = CASE WHEN x.expired THEN 'skipped' ELSE 'failed' END, lease_id = NULL
  FROM finished x WHERE d.id = x.id;
END;
$$;

CREATE FUNCTION public.claim_notification_deliveries(p_limit integer DEFAULT 12)
RETURNS TABLE (delivery_id uuid, lease_id uuid)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  event notification_private.events;
  next_cursor uuid;
  expanded integer;
BEGIN
  FOR event IN
    SELECT e.* FROM notification_private.events e
    WHERE NOT e.fanout_complete AND e.expires_at > now()
    ORDER BY e.fanout_at, e.id LIMIT 8 FOR UPDATE SKIP LOCKED
  LOOP
    WITH page AS MATERIALIZED (
      SELECT i.installation_id, i.recipient_id
      FROM notification_private.eligible_installations(
        event.kind, event.request_id, event.donor_id, event.fanout_cursor, NULL, event.created_at
      ) i
      ORDER BY i.installation_id LIMIT 100
    ), inserted AS (
      INSERT INTO notification_private.deliveries (event_id, installation_id, recipient_id)
      SELECT event.id, p.installation_id, p.recipient_id FROM page p
      ON CONFLICT (event_id, installation_id) DO NOTHING
    )
    SELECT (SELECT p.installation_id FROM page p ORDER BY p.installation_id DESC LIMIT 1),
           (SELECT count(*)::integer FROM page)
    INTO next_cursor, expanded;
    UPDATE notification_private.events e SET
      fanout_at = clock_timestamp(), fanout_cursor = COALESCE(next_cursor, e.fanout_cursor),
      fanout_complete = expanded < 100
    WHERE e.id = event.id;
  END LOOP;

  RETURN QUERY
  WITH due AS (
    SELECT d.id FROM notification_private.deliveries d
    JOIN notification_private.events e ON e.id = d.event_id
    WHERE d.outcome = 'pending' AND d.attempts < 5 AND d.available_at <= now()
      AND e.expires_at > now()
    ORDER BY d.available_at, d.id LIMIT LEAST(GREATEST(COALESCE(p_limit, 12), 1), 24)
    FOR UPDATE OF d SKIP LOCKED
  )
  UPDATE notification_private.deliveries d SET attempts = d.attempts + 1,
    lease_id = gen_random_uuid(), available_at = now() + interval '2 minutes'
  FROM due WHERE d.id = due.id RETURNING d.id, d.lease_id;
END;
$$;

CREATE FUNCTION public.notification_delivery_target(p_delivery uuid, p_lease uuid)
RETURNS TABLE (kind text, request_id uuid, device_token text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT e.kind, e.request_id, i.device_token
  FROM notification_private.deliveries d
  JOIN notification_private.events e ON e.id = d.event_id
  CROSS JOIN LATERAL notification_private.eligible_installations(
    e.kind, e.request_id, e.donor_id, NULL, d.installation_id, e.created_at
  ) i
  WHERE d.id = p_delivery AND d.lease_id = p_lease AND d.outcome = 'pending'
    AND d.available_at > now() AND e.expires_at > now() AND i.recipient_id = d.recipient_id
  LIMIT 1;
$$;

CREATE FUNCTION public.finish_notification_delivery(
  p_delivery uuid, p_lease uuid, p_result text, p_token text DEFAULT NULL
) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  install_id uuid;
  recipient uuid;
BEGIN
  IF p_result IS NULL OR p_result NOT IN ('sent', 'skipped', 'retry', 'failed', 'unregistered', 'deferred') THEN
    RAISE EXCEPTION 'invalid delivery outcome' USING ERRCODE = '22023';
  END IF;
  UPDATE notification_private.deliveries d
  SET lease_id = NULL,
      attempts = CASE WHEN p_result = 'deferred' THEN GREATEST(d.attempts - 1, 0) ELSE d.attempts END,
      available_at = now() + CASE
        WHEN p_result = 'deferred' THEN interval '1 minute'
        ELSE interval '30 seconds' * (1 << LEAST(d.attempts - 1, 4))
      END,
      outcome = CASE
        WHEN p_result IN ('retry', 'deferred') AND (d.attempts < 5 OR p_result = 'deferred') THEN 'pending'
        WHEN p_result IN ('sent', 'skipped') THEN p_result
        ELSE 'failed'
      END
  WHERE d.id = p_delivery AND d.lease_id = p_lease AND d.outcome = 'pending'
    AND d.available_at > now()
  RETURNING d.installation_id, d.recipient_id INTO install_id, recipient;

  IF NOT FOUND OR p_result <> 'unregistered' THEN RETURN; END IF;
  -- Do not clear a rotated token or a new account's registration. The
  -- expiry invalidates it without removing the recorded delivery outcome.
  UPDATE notification_private.installations i SET expires_at = now()
  WHERE i.id = install_id AND i.user_id = recipient AND i.token = p_token;
END;
$$;

-- Register a Cron job for this function separately after delivery is approved.
-- Existing Vault values are only read at runtime, never written by this migration.
CREATE FUNCTION notification_private.wake_worker() RETURNS void
LANGUAGE plpgsql SET search_path = '' AS $$
DECLARE
  api_url text;
  service_key text;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM notification_private.events e
    WHERE NOT e.fanout_complete AND e.expires_at > now()
  ) AND NOT EXISTS (
    SELECT 1 FROM notification_private.deliveries d
    JOIN notification_private.events e ON e.id = d.event_id
    WHERE d.outcome = 'pending' AND d.attempts < 5 AND d.available_at <= now()
      AND e.expires_at > now()
  ) THEN
    RETURN;
  END IF;

  SELECT s.decrypted_secret INTO api_url FROM vault.decrypted_secrets s
  WHERE s.name = 'SUPABASE_URL';
  SELECT s.decrypted_secret INTO service_key FROM vault.decrypted_secrets s
  WHERE s.name = 'SUPABASE_SERVICE_ROLE_KEY';
  IF NULLIF(btrim(api_url), '') IS NULL OR NULLIF(btrim(service_key), '') IS NULL THEN
    RETURN;
  END IF;

  PERFORM net.http_post(
    url := rtrim(api_url, '/') || '/functions/v1/process-notification-outbox',
    headers := jsonb_build_object(
      'Content-Type', 'application/json', 'Authorization', 'Bearer ' || service_key
    ),
    body := '{}'::jsonb,
    timeout_milliseconds := 50000
  );
END;
$$;

REVOKE ALL ON ALL FUNCTIONS IN SCHEMA notification_private FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.notify_request_resolved() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.register_notification_installation(text, text),
  public.revoke_notification_installation(text), public.revoke_current_notification_installations(),
  public.notification_installation_settings(text),
  public.set_installation_community_sos(text, boolean)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.register_notification_installation(text, text),
  public.revoke_notification_installation(text), public.revoke_current_notification_installations(),
  public.notification_installation_settings(text),
  public.set_installation_community_sos(text, boolean) TO authenticated;

REVOKE ALL ON FUNCTION public.notification_event_exists(text, uuid, uuid),
  public.claim_notification_deliveries(integer), public.notification_delivery_target(uuid, uuid),
  public.finish_notification_delivery(uuid, uuid, text, text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.notification_event_exists(text, uuid, uuid),
  public.claim_notification_deliveries(integer), public.notification_delivery_target(uuid, uuid),
  public.finish_notification_delivery(uuid, uuid, text, text) TO service_role;

COMMIT;
