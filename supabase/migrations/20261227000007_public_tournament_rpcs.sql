-- ============================================================================
-- Classico Pro v4 — Migration 0007: Public Tournament Web RPCs (Hardened)
-- Uses `public_slug` EXCLUSIVELY — ZERO `tenant_id` / `machine_id` exposure!
-- Fixes all audited public portal bugs:
--   1. No x-machine-id QR leak (public_slug only)
--   2. Atomic `is_nickname_taken` check inside UNIQUE partial index + RPC
--   3. Rejects late entry when status <> 'registration' or full or closed
--   4. Accurate `pending` vs `approved` player state in `verify_player_login`
--   5. Enriched public payload: standings, fixtures, prizes & logo_id
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Enriched get_public_tournament(public_slug)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_public_tournament(p_public_slug TEXT)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_t public.tournaments%ROWTYPE;
  v_approved INTEGER := 0;
  v_pending INTEGER := 0;
  v_players JSONB;
  v_matches JSONB;
  v_taken_logos JSONB;
BEGIN
  SELECT t.* INTO v_t
  FROM public.tournaments t
  JOIN public.tenants tn ON tn.id = t.tenant_id
  WHERE t.public_slug = LOWER(TRIM(COALESCE(p_public_slug, '')))
    AND t.deleted_at IS NULL
    AND t.is_archived = FALSE
    AND tn.deleted_at IS NULL
    AND tn.license_status = 'active'
  LIMIT 1;

  IF NOT FOUND THEN
    RETURN NULL;
  END IF;

  SELECT
    COUNT(*) FILTER (WHERE approval_status = 'approved'),
    COUNT(*) FILTER (WHERE approval_status = 'pending')
  INTO v_approved, v_pending
  FROM public.tournament_players p
  WHERE p.tournament_id = v_t.id
    AND p.deleted_at IS NULL;

  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'id', p.id,
    'nickname', p.nickname,
    'logo_id', p.logo_id,
    'approval_status', p.approval_status,
    'group_index', p.group_index,
    'seed_order', p.seed_order
  ) ORDER BY COALESCE(p.seed_order, 9999), p.created_at), '[]'::jsonb)
  INTO v_players
  FROM public.tournament_players p
  WHERE p.tournament_id = v_t.id
    AND p.deleted_at IS NULL
    AND p.approval_status <> 'rejected';

  SELECT COALESCE(jsonb_agg(DISTINCT p.logo_id), '[]'::jsonb)
  INTO v_taken_logos
  FROM public.tournament_players p
  WHERE p.tournament_id = v_t.id
    AND p.deleted_at IS NULL
    AND p.approval_status <> 'rejected';

  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'id', m.id,
    'stage', m.stage,
    'group_index', m.group_index,
    'round_number', m.round_number,
    'match_order', m.match_order,
    'player_a_id', m.player_a_id,
    'player_b_id', m.player_b_id,
    'score_a', m.score_a,
    'score_b', m.score_b,
    'penalties_a', m.penalties_a,
    'penalties_b', m.penalties_b,
    'winner_id', m.winner_id,
    'is_bye', m.is_bye,
    'is_completed', m.is_completed,
    'referee_name', m.referee_name,
    'next_match_id', m.next_match_id,
    'next_match_slot', m.next_match_slot
  ) ORDER BY m.stage, COALESCE(m.group_index, 0), m.round_number, m.match_order), '[]'::jsonb)
  INTO v_matches
  FROM public.tournament_matches m
  WHERE m.tournament_id = v_t.id
    AND m.deleted_at IS NULL;

  RETURN jsonb_build_object(
    'public_slug', v_t.public_slug,
    'title', v_t.title,
    'mode', v_t.mode,
    'status', v_t.status,
    'entry_fee_piasters', v_t.entry_fee_piasters,
    'max_players', v_t.max_players,
    'groups_count', v_t.groups_count,
    'players_per_group', v_t.players_per_group,
    'qualifiers_count', v_t.qualifiers_count,
    'is_registration_open', v_t.is_registration_open AND v_t.status = 'registration' AND v_approved < v_t.max_players,
    'prizes', v_t.prizes_json,
    'payment_methods', jsonb_build_object(
      'cash', CASE
        WHEN LOWER(COALESCE(v_t.payment_methods_json ->> 'cash', '')) IN ('true', 'false')
          THEN (v_t.payment_methods_json ->> 'cash')::boolean
        ELSE TRUE
      END,
      'instapay', COALESCE(v_t.payment_methods_json ->> 'instapay', ''),
      'wallet', COALESCE(v_t.payment_methods_json ->> 'wallet', '')
    ),
    'approved_players_count', v_approved,
    'pending_players_count', v_pending,
    'taken_logo_ids', v_taken_logos,
    'players', v_players,
    'matches', v_matches,
    'server_now_utc', NOW()
  );
END;
$$;
REVOKE EXECUTE ON FUNCTION public.get_public_tournament(TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_public_tournament(TEXT) TO anon, authenticated, service_role;

-- ----------------------------------------------------------------------------
-- 2. Check if nickname is taken (fixes missing isNicknameTaken in legacy V3!)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.is_public_nickname_taken(
  p_public_slug TEXT,
  p_nickname TEXT
)
RETURNS BOOLEAN
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_tid UUID;
  v_nick TEXT := LOWER(TRIM(COALESCE(p_nickname, '')));
BEGIN
  IF v_nick = '' THEN
    RETURN FALSE;
  END IF;

  SELECT t.id INTO v_tid
  FROM public.tournaments t
  JOIN public.tenants tn ON tn.id = t.tenant_id
  WHERE t.public_slug = LOWER(TRIM(COALESCE(p_public_slug, '')))
    AND t.deleted_at IS NULL
    AND t.is_archived = FALSE
    AND tn.deleted_at IS NULL
    AND tn.license_status = 'active'
  LIMIT 1;

  IF v_tid IS NULL THEN
    RETURN FALSE;
  END IF;

  RETURN EXISTS (
    SELECT 1 FROM public.tournament_players p
    WHERE p.tournament_id = v_tid
      AND p.deleted_at IS NULL
      AND p.approval_status <> 'rejected'
      AND LOWER(TRIM(p.nickname)) = v_nick
  );
END;
$$;
REVOKE EXECUTE ON FUNCTION public.is_public_nickname_taken(TEXT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.is_public_nickname_taken(TEXT, TEXT) TO anon, authenticated, service_role;

-- ----------------------------------------------------------------------------
-- 3. register_public_player (atomic late-entry guard, free fee handling,
--    unique nickname guard, SHA-256 player token hash — NEVER plaintext!)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.register_public_player(
  p_public_slug TEXT,
  p_full_name TEXT,
  p_nickname TEXT,
  p_phone TEXT,
  p_logo_id INTEGER DEFAULT 0,
  p_sender_number TEXT DEFAULT NULL,
  p_transaction_ref TEXT DEFAULT NULL,
  p_player_pin_hash TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_t public.tournaments%ROWTYPE;
  v_approved INTEGER := 0;
  v_full_name TEXT := TRIM(COALESCE(p_full_name, ''));
  v_nick TEXT := TRIM(COALESCE(p_nickname, ''));
  v_phone TEXT := TRIM(COALESCE(p_phone, ''));
  v_logo INTEGER := LEAST(GREATEST(COALESCE(p_logo_id, 0), 0), 63);
  v_pin_hash TEXT := NULLIF(LOWER(TRIM(COALESCE(p_player_pin_hash, ''))), '');
  v_player_id UUID;
  v_payment_status TEXT;
  v_pending_count INTEGER := 0;
BEGIN
  IF LENGTH(v_full_name) < 2 OR LENGTH(v_full_name) > 80
     OR LENGTH(v_nick) < 2 OR LENGTH(v_nick) > 40 THEN
    RETURN jsonb_build_object('ok', FALSE, 'error', 'INVALID_NAME', 'message', 'الاسم واللقب يجب أن يكونا بين حرفين و40/80 حرفاً.');
  END IF;

  IF LENGTH(v_phone) > 24
     OR LENGTH(COALESCE(p_sender_number, '')) > 32
     OR LENGTH(COALESCE(p_transaction_ref, '')) > 64 THEN
    RETURN jsonb_build_object('ok', FALSE, 'error', 'INPUT_TOO_LONG', 'message', 'أحد الحقول يتجاوز الطول المسموح.');
  END IF;

  IF v_pin_hash IS NULL OR v_pin_hash !~ '^[0-9a-f]{64}$' THEN
    RETURN jsonb_build_object('ok', FALSE, 'error', 'INVALID_PIN_HASH', 'message', 'رمز الدخول مطلوب وغير صالح.');
  END IF;

  SELECT t.* INTO v_t
  FROM public.tournaments t
  JOIN public.tenants tn ON tn.id = t.tenant_id
  WHERE t.public_slug = LOWER(TRIM(COALESCE(p_public_slug, '')))
    AND t.deleted_at IS NULL
    AND t.is_archived = FALSE
    AND tn.deleted_at IS NULL
    AND tn.license_status = 'active'
  FOR UPDATE OF t;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', FALSE, 'error', 'TOURNAMENT_NOT_FOUND', 'message', 'البطولة غير موجودة أو غير متاحة.');
  END IF;

  -- Strictly close late entry!
  IF NOT v_t.is_registration_open OR v_t.status <> 'registration' THEN
    RETURN jsonb_build_object('ok', FALSE, 'error', 'REGISTRATION_CLOSED', 'message', 'تم إغلاق باب التسجيل لهذه البطولة.');
  END IF;

  SELECT COUNT(*) INTO v_approved
  FROM public.tournament_players p
  WHERE p.tournament_id = v_t.id
    AND p.deleted_at IS NULL
    AND p.approval_status = 'approved';

  IF v_approved >= v_t.max_players THEN
    RETURN jsonb_build_object('ok', FALSE, 'error', 'TOURNAMENT_FULL', 'message', 'اكتمل العدد الأقصى للاعبين.');
  END IF;

  SELECT COUNT(*) INTO v_pending_count
  FROM public.tournament_players p
  WHERE p.tournament_id = v_t.id
    AND p.deleted_at IS NULL
    AND p.approval_status = 'pending';

  IF v_pending_count >= (v_t.max_players * 3) THEN
    RETURN jsonb_build_object('ok', FALSE, 'error', 'PENDING_QUEUE_FULL', 'message', 'تم بلوغ الحد الأقصى لطلبات الانتظار حالياً.');
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.tournament_players p
    WHERE p.tournament_id = v_t.id
      AND p.deleted_at IS NULL
      AND p.approval_status <> 'rejected'
      AND LOWER(TRIM(p.nickname)) = LOWER(v_nick)
  ) THEN
    RETURN jsonb_build_object('ok', FALSE, 'error', 'NICKNAME_TAKEN', 'message', 'اللقب مستخدم بالفعل داخل هذه البطولة.');
  END IF;

  -- Free tournaments mark payment_status='free' (approval still pending admin review)
  v_payment_status := CASE WHEN v_t.entry_fee_piasters = 0 THEN 'free' ELSE 'pending' END;

  INSERT INTO public.tournament_players (
    tenant_id, tournament_id, full_name, nickname, phone, logo_id,
    approval_status, payment_status, paid_piasters,
    sender_number, transaction_ref, player_token_hash
  ) VALUES (
    v_t.tenant_id, v_t.id, v_full_name, v_nick, NULLIF(v_phone, ''), v_logo,
    'pending', v_payment_status, 0,
    NULLIF(TRIM(COALESCE(p_sender_number, '')), ''),
    NULLIF(TRIM(COALESCE(p_transaction_ref, '')), ''),
    v_pin_hash
  )
  RETURNING id INTO v_player_id;

  RETURN jsonb_build_object(
    'ok', TRUE,
    'player_id', v_player_id,
    'nickname', v_nick,
    'approval_status', 'pending',
    'payment_status', v_payment_status,
    'server_now_utc', NOW()
  );
EXCEPTION
  WHEN unique_violation THEN
    RETURN jsonb_build_object('ok', FALSE, 'error', 'NICKNAME_TAKEN', 'message', 'اللقب مستخدم بالفعل داخل هذه البطولة.');
END;
$$;
REVOKE EXECUTE ON FUNCTION public.register_public_player(TEXT, TEXT, TEXT, TEXT, INTEGER, TEXT, TEXT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.register_public_player(TEXT, TEXT, TEXT, TEXT, INTEGER, TEXT, TEXT, TEXT) TO anon, authenticated, service_role;

-- ----------------------------------------------------------------------------
-- 4. Server-side PIN brute-force throttle table (locked from anon/auth)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.tournament_pin_attempts (
  tournament_id UUID NOT NULL REFERENCES public.tournaments(id) ON DELETE CASCADE,
  nickname_norm TEXT NOT NULL,
  failed_count INTEGER NOT NULL DEFAULT 0,
  locked_until TIMESTAMPTZ,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (tournament_id, nickname_norm)
);
ALTER TABLE public.tournament_pin_attempts ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.tournament_pin_attempts FROM PUBLIC, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 5. verify_player_login (fixes legacy 404, accurate pending status & lockout!)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.verify_player_login(
  p_public_slug TEXT,
  p_nickname TEXT,
  p_player_pin_hash TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_t public.tournaments%ROWTYPE;
  v_p public.tournament_players%ROWTYPE;
  v_nick TEXT := LOWER(TRIM(COALESCE(p_nickname, '')));
  v_hash TEXT := LOWER(TRIM(COALESCE(p_player_pin_hash, '')));
  v_locked_until TIMESTAMPTZ;
  v_failed INTEGER := 0;
  v_next_match JSONB;
BEGIN
  IF v_nick = '' OR LENGTH(v_nick) > 40 OR v_hash !~ '^[0-9a-f]{64}$' THEN
    RETURN jsonb_build_object('ok', FALSE, 'error', 'INVALID_CREDENTIALS', 'message', 'بيانات الدخول غير صحيحة.');
  END IF;

  SELECT t.* INTO v_t
  FROM public.tournaments t
  JOIN public.tenants tn ON tn.id = t.tenant_id
  WHERE t.public_slug = LOWER(TRIM(COALESCE(p_public_slug, '')))
    AND t.deleted_at IS NULL
    AND t.is_archived = FALSE
    AND tn.deleted_at IS NULL
    AND tn.license_status = 'active'
  LIMIT 1;

  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok', FALSE, 'error', 'TOURNAMENT_NOT_FOUND', 'message', 'البطولة غير موجودة.');
  END IF;

  SELECT a.locked_until, a.failed_count INTO v_locked_until, v_failed
  FROM public.tournament_pin_attempts a
  WHERE a.tournament_id = v_t.id AND a.nickname_norm = v_nick;

  IF v_locked_until IS NOT NULL AND v_locked_until > NOW() THEN
    RETURN jsonb_build_object('ok', FALSE, 'error', 'RATE_LIMITED', 'message', 'تم قفل المحاولات مؤقتاً — حاول بعد 15 دقيقة.');
  END IF;

  SELECT p.* INTO v_p
  FROM public.tournament_players p
  WHERE p.tournament_id = v_t.id
    AND p.deleted_at IS NULL
    AND LOWER(TRIM(p.nickname)) = v_nick
    AND p.player_token_hash = v_hash
  LIMIT 1;

  IF NOT FOUND THEN
    INSERT INTO public.tournament_pin_attempts (tournament_id, nickname_norm, failed_count, locked_until, updated_at)
    VALUES (v_t.id, v_nick, 1, NULL, NOW())
    ON CONFLICT (tournament_id, nickname_norm) DO UPDATE SET
      failed_count = CASE
        WHEN tournament_pin_attempts.locked_until IS NOT NULL AND tournament_pin_attempts.locked_until <= NOW() THEN 1
        ELSE tournament_pin_attempts.failed_count + 1
      END,
      locked_until = CASE
        WHEN tournament_pin_attempts.failed_count + 1 >= 5 THEN NOW() + INTERVAL '15 minutes'
        ELSE NULL
      END,
      updated_at = NOW();
    RETURN jsonb_build_object('ok', FALSE, 'error', 'INVALID_CREDENTIALS', 'message', 'اللقب أو رمز الدخول غير صحيح.');
  END IF;

  DELETE FROM public.tournament_pin_attempts WHERE tournament_id = v_t.id AND nickname_norm = v_nick;

  SELECT jsonb_build_object(
    'id', m.id,
    'stage', m.stage,
    'group_index', m.group_index,
    'round_number', m.round_number,
    'match_order', m.match_order,
    'opponent_nickname', CASE
      WHEN m.player_a_id = v_p.id THEN pb.nickname
      ELSE pa.nickname
    END,
    'opponent_logo_id', CASE
      WHEN m.player_a_id = v_p.id THEN pb.logo_id
      ELSE pa.logo_id
    END,
    'referee_name', m.referee_name
  ) INTO v_next_match
  FROM public.tournament_matches m
  LEFT JOIN public.tournament_players pa ON pa.id = m.player_a_id
  LEFT JOIN public.tournament_players pb ON pb.id = m.player_b_id
  WHERE m.tournament_id = v_t.id
    AND m.deleted_at IS NULL
    AND m.is_completed = FALSE
    AND (m.player_a_id = v_p.id OR m.player_b_id = v_p.id)
  ORDER BY
    CASE m.stage WHEN 'group' THEN 1 WHEN 'league' THEN 1 ELSE 2 END,
    m.round_number,
    m.match_order
  LIMIT 1;

  RETURN jsonb_build_object(
    'ok', TRUE,
    'player', jsonb_build_object(
      'id', v_p.id,
      'nickname', v_p.nickname,
      'logo_id', v_p.logo_id,
      'approval_status', v_p.approval_status,
      'payment_status', v_p.payment_status,
      'paid_piasters', v_p.paid_piasters,
      'remaining_piasters', CASE
        WHEN v_p.approval_status = 'rejected' THEN 0
        ELSE GREATEST(0, v_t.entry_fee_piasters - v_p.paid_piasters)
      END,
      'group_index', v_p.group_index,
      'next_match', v_next_match
    ),
    'server_now_utc', NOW()
  );
END;
$$;
REVOKE EXECUTE ON FUNCTION public.verify_player_login(TEXT, TEXT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.verify_player_login(TEXT, TEXT, TEXT) TO anon, authenticated, service_role;

NOTIFY pgrst, 'reload schema';
