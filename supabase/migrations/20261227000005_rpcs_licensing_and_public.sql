-- ============================================================================
-- Classico Pro v4 — Migration 0005: Atomic RPCs, Consent-Based Link Handshake,
-- Portal Admin RPCs (service_role ONLY) & Public Tournament Slug RPCs (Hardened)
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Authoritative Server Clock (Anti-Clock-Tampering & Date Parity)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.rpc_server_now()
RETURNS TIMESTAMPTZ
LANGUAGE sql
STABLE
SET search_path = public
AS $$
  SELECT NOW();
$$;
REVOKE EXECUTE ON FUNCTION public.rpc_server_now() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.rpc_server_now() TO anon, authenticated, service_role;

-- ----------------------------------------------------------------------------
-- 2. Service-Only: Ensure Tenant (Strictly Blocks Subordinate Escalation!)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.rpc_ensure_tenant(
  p_master_serial TEXT,
  p_device_serial TEXT DEFAULT NULL,
  p_business_name TEXT DEFAULT 'Classico Pro'
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, app_security
AS $$
DECLARE
  v_master TEXT := UPPER(TRIM(COALESCE(p_master_serial, '')));
  v_device TEXT := UPPER(TRIM(COALESCE(p_device_serial, '')));
  v_tenant_id UUID;
BEGIN
  IF LENGTH(v_master) < 8 THEN
    RAISE EXCEPTION 'INVALID_MASTER_SERIAL';
  END IF;

  -- Strictly reject Master enrollment if serial is actively linked subordinate (fixes S2-C3)
  IF EXISTS (
    SELECT 1 FROM public.linked_device_grants
    WHERE employee_serial = v_master
      AND is_active = TRUE
  ) THEN
    RAISE EXCEPTION 'SERIAL_IS_LINKED: Unlink subordinate device before registering as Master.';
  END IF;

  -- Subordinate lookup must verify active grant
  IF v_device <> '' AND v_device <> v_master THEN
    SELECT tenant_id INTO v_tenant_id
    FROM public.linked_device_grants
    WHERE employee_serial = v_device
      AND master_serial = v_master
      AND is_active = TRUE
    LIMIT 1;
    RETURN v_tenant_id;
  END IF;

  SELECT id INTO v_tenant_id
  FROM public.tenants
  WHERE master_device_serial = v_master
    AND deleted_at IS NULL
  LIMIT 1;

  IF v_tenant_id IS NULL THEN
    INSERT INTO public.tenants (business_name, master_device_serial, license_status, max_devices)
    VALUES (COALESCE(NULLIF(TRIM(p_business_name), ''), 'Classico Pro'), v_master, 'active', 10)
    ON CONFLICT (master_device_serial) DO NOTHING
    RETURNING id INTO v_tenant_id;

    IF v_tenant_id IS NULL THEN
      SELECT id INTO v_tenant_id
      FROM public.tenants
      WHERE master_device_serial = v_master
        AND deleted_at IS NULL
      LIMIT 1;
    END IF;
  END IF;

  IF v_tenant_id IS NULL THEN
    RAISE EXCEPTION 'TENANT_SOFT_DELETED';
  END IF;

  RETURN v_tenant_id;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.rpc_ensure_tenant(TEXT, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.rpc_ensure_tenant(TEXT, TEXT, TEXT) TO service_role;

-- ----------------------------------------------------------------------------
-- 3. Authenticated Master / Subordinate Device Management RPCs
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.rpc_create_device_link_request(
  p_target_serial TEXT,
  p_employee_name TEXT,
  p_platform TEXT,
  p_role TEXT,
  p_permissions_json JSONB DEFAULT '{}'::jsonb,
  p_branch_id UUID DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, app_security
AS $$
DECLARE
  v_tenant_id UUID := app_security.auth_tenant_id();
  v_master_serial TEXT := app_security.auth_device_serial();
  v_target TEXT := UPPER(TRIM(COALESCE(p_target_serial, '')));
  v_business_name TEXT;
  v_req_id UUID;
BEGIN
  IF v_tenant_id IS NULL OR NOT app_security.auth_is_master() THEN
    RAISE EXCEPTION 'FORBIDDEN_MASTER_ONLY';
  END IF;
  IF LENGTH(v_target) < 8 OR v_target = v_master_serial THEN
    RAISE EXCEPTION 'INVALID_TARGET_SERIAL';
  END IF;
  IF p_branch_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.branches
    WHERE id = p_branch_id AND tenant_id = v_tenant_id AND deleted_at IS NULL
  ) THEN
    RAISE EXCEPTION 'INVALID_BRANCH_ID';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.linked_device_grants
    WHERE employee_serial = v_target
      AND tenant_id <> v_tenant_id
      AND is_active = TRUE
  ) THEN
    RAISE EXCEPTION 'DEVICE_ALREADY_LINKED_TO_OTHER_TENANT';
  END IF;

  SELECT business_name INTO v_business_name FROM public.tenants WHERE id = v_tenant_id;

  UPDATE public.device_link_requests
  SET status = 'cancelled', updated_at = NOW()
  WHERE tenant_id = v_tenant_id
    AND target_serial = v_target
    AND status = 'pending';

  INSERT INTO public.device_link_requests (
    tenant_id, branch_id, master_serial, business_name, target_serial,
    employee_name, platform, role, permissions_json, status
  ) VALUES (
    v_tenant_id, p_branch_id, v_master_serial, COALESCE(v_business_name, 'Classico Pro'), v_target,
    COALESCE(NULLIF(TRIM(p_employee_name), ''), 'موظف'),
    COALESCE(NULLIF(TRIM(p_platform), ''), 'android'),
    COALESCE(NULLIF(TRIM(p_role), ''), 'cashier'),
    COALESCE(p_permissions_json, '{}'::jsonb), 'pending'
  ) RETURNING id INTO v_req_id;

  INSERT INTO public.audit_logs (tenant_id, device_id, action, severity, entity_type, entity_id, summary)
  VALUES (v_tenant_id, app_security.auth_device_id(), 'device_link_requested', 'info', 'device_link_request', v_req_id::text, 'Link requested for ' || v_target);

  RETURN jsonb_build_object(
    'ok', TRUE,
    'request_id', v_req_id,
    'target_serial', v_target,
    'server_now_utc', NOW()
  );
END;
$$;
REVOKE EXECUTE ON FUNCTION public.rpc_create_device_link_request(TEXT, TEXT, TEXT, TEXT, JSONB, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.rpc_create_device_link_request(TEXT, TEXT, TEXT, TEXT, JSONB, UUID) TO authenticated;

CREATE OR REPLACE FUNCTION public.rpc_cancel_device_link_request(p_request_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, app_security
AS $$
BEGIN
  IF NOT app_security.auth_is_master() THEN
    RAISE EXCEPTION 'FORBIDDEN_MASTER_ONLY';
  END IF;
  UPDATE public.device_link_requests
  SET status = 'cancelled', updated_at = NOW()
  WHERE id = p_request_id
    AND tenant_id = app_security.auth_tenant_id()
    AND status = 'pending';
END;
$$;
REVOKE EXECUTE ON FUNCTION public.rpc_cancel_device_link_request(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.rpc_cancel_device_link_request(UUID) TO authenticated;

CREATE OR REPLACE FUNCTION public.rpc_master_revoke_linked_device(p_employee_serial TEXT)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, app_security
AS $$
DECLARE
  v_tenant_id UUID := app_security.auth_tenant_id();
  v_target TEXT := UPPER(TRIM(COALESCE(p_employee_serial, '')));
BEGIN
  IF v_tenant_id IS NULL OR NOT app_security.auth_is_master() THEN
    RAISE EXCEPTION 'FORBIDDEN_MASTER_ONLY';
  END IF;

  UPDATE public.linked_device_grants
  SET is_active = FALSE, bound_public_key = NULL, updated_at = NOW()
  WHERE tenant_id = v_tenant_id AND employee_serial = v_target;

  UPDATE public.tenant_devices
  SET is_active = FALSE, bound_public_key = NULL, deleted_at = NOW(), updated_at = NOW()
  WHERE tenant_id = v_tenant_id AND device_serial = v_target AND is_master = FALSE;

  INSERT INTO public.audit_logs (tenant_id, device_id, action, severity, entity_type, entity_id, summary)
  VALUES (v_tenant_id, app_security.auth_device_id(), 'device_revoked', 'warning', 'tenant_device', v_target, 'Revoked subordinate device ' || v_target);
END;
$$;
REVOKE EXECUTE ON FUNCTION public.rpc_master_revoke_linked_device(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.rpc_master_revoke_linked_device(TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.rpc_unlink_self_device()
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, app_security
AS $$
DECLARE
  v_tenant_id UUID := app_security.auth_tenant_id();
  v_serial TEXT := app_security.auth_device_serial();
BEGIN
  IF v_tenant_id IS NULL OR v_serial = '' OR NOT app_security.auth_is_active_device() OR app_security.auth_is_master() THEN
    RAISE EXCEPTION 'FORBIDDEN_SUBORDINATE_ONLY';
  END IF;

  UPDATE public.linked_device_grants
  SET is_active = FALSE, bound_public_key = NULL, updated_at = NOW()
  WHERE tenant_id = v_tenant_id AND employee_serial = v_serial;

  UPDATE public.tenant_devices
  SET is_active = FALSE, bound_public_key = NULL, deleted_at = NOW(), updated_at = NOW()
  WHERE tenant_id = v_tenant_id AND device_serial = v_serial AND is_master = FALSE;

  INSERT INTO public.audit_logs (tenant_id, device_id, action, severity, entity_type, entity_id, summary)
  VALUES (v_tenant_id, app_security.auth_device_id(), 'device_self_unlinked', 'warning', 'tenant_device', v_serial, 'Subordinate device unlinked itself: ' || v_serial);
END;
$$;
REVOKE EXECUTE ON FUNCTION public.rpc_unlink_self_device() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.rpc_unlink_self_device() TO authenticated;

-- ----------------------------------------------------------------------------
-- 4. Service-Only Link Approval (Fixes Cross-Tenant Conflict S2-C2!)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.rpc_approve_device_link_request(
  p_request_id UUID,
  p_target_serial TEXT,
  p_target_public_key TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, app_security
AS $$
DECLARE
  v_req public.device_link_requests%ROWTYPE;
  v_target TEXT := UPPER(TRIM(COALESCE(p_target_serial, '')));
  v_pub_key TEXT := LOWER(TRIM(COALESCE(p_target_public_key, '')));
BEGIN
  IF p_request_id IS NULL OR LENGTH(v_target) < 8 OR v_pub_key !~ '^[0-9a-f]{64}$' THEN
    RAISE EXCEPTION 'INVALID_APPROVAL_INPUT';
  END IF;

  SELECT * INTO v_req FROM public.device_link_requests WHERE id = p_request_id FOR UPDATE;
  IF NOT FOUND OR v_req.target_serial <> v_target THEN
    RAISE EXCEPTION 'LINK_REQUEST_NOT_FOUND';
  END IF;
  IF v_req.status <> 'pending' OR v_req.expires_at < NOW() THEN
    RAISE EXCEPTION 'LINK_REQUEST_EXPIRED_OR_HANDLED';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.tenants
    WHERE id = v_req.tenant_id AND deleted_at IS NULL AND license_status = 'active'
  ) THEN
    RAISE EXCEPTION 'TENANT_INACTIVE';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.linked_device_grants
    WHERE employee_serial = v_target AND is_active = TRUE AND tenant_id <> v_req.tenant_id
  ) THEN
    RAISE EXCEPTION 'DEVICE_ALREADY_LINKED_TO_OTHER_TENANT';
  END IF;

  INSERT INTO public.linked_device_grants (
    employee_serial, master_serial, tenant_id, branch_id, bound_public_key,
    employee_name, platform, role, is_active, permissions_json, updated_at
  ) VALUES (
    v_target, v_req.master_serial, v_req.tenant_id, v_req.branch_id, v_pub_key,
    v_req.employee_name, v_req.platform, v_req.role, TRUE, v_req.permissions_json, NOW()
  )
  ON CONFLICT (employee_serial) DO UPDATE SET
    master_serial = EXCLUDED.master_serial,
    tenant_id = EXCLUDED.tenant_id,
    branch_id = EXCLUDED.branch_id,
    bound_public_key = EXCLUDED.bound_public_key,
    employee_name = EXCLUDED.employee_name,
    platform = EXCLUDED.platform,
    role = EXCLUDED.role,
    is_active = TRUE,
    permissions_json = EXCLUDED.permissions_json,
    updated_at = NOW();

  INSERT INTO public.tenant_devices (
    tenant_id, branch_id, device_serial, bound_public_key, device_label,
    platform, role, is_master, is_active, permissions_json, deleted_at, updated_at
  ) VALUES (
    v_req.tenant_id, v_req.branch_id, v_target, v_pub_key, v_req.employee_name,
    v_req.platform, v_req.role, FALSE, TRUE, v_req.permissions_json, NULL, NOW()
  )
  ON CONFLICT (tenant_id, device_serial) DO UPDATE SET
    branch_id = EXCLUDED.branch_id,
    bound_public_key = EXCLUDED.bound_public_key,
    device_label = EXCLUDED.device_label,
    platform = EXCLUDED.platform,
    role = EXCLUDED.role,
    is_active = TRUE,
    permissions_json = EXCLUDED.permissions_json,
    deleted_at = NULL,
    updated_at = NOW();

  UPDATE public.device_link_requests
  SET status = 'approved', target_public_key = v_pub_key, updated_at = NOW()
  WHERE id = p_request_id;

  UPDATE public.device_link_requests
  SET status = 'cancelled', updated_at = NOW()
  WHERE target_serial = v_target AND id <> p_request_id AND status = 'pending';

  INSERT INTO public.audit_logs (tenant_id, action, severity, entity_type, entity_id, summary)
  VALUES (v_req.tenant_id, 'device_link_approved', 'info', 'tenant_device', v_target, 'Approved linked device ' || v_target);

  RETURN jsonb_build_object(
    'ok', TRUE,
    'tenant_id', v_req.tenant_id,
    'master_serial', v_req.master_serial,
    'role', v_req.role,
    'server_now_utc', NOW()
  );
END;
$$;
REVOKE EXECUTE ON FUNCTION public.rpc_approve_device_link_request(UUID, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.rpc_approve_device_link_request(UUID, TEXT, TEXT) TO service_role;

-- ----------------------------------------------------------------------------
-- 5. Service-Only Portal Admin RPC: Replace Master Serial (Hardened S2-H7!)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.rpc_replace_master_serial(
  p_old_serial TEXT,
  p_new_serial TEXT,
  p_reason TEXT DEFAULT 'Replaced via owner portal'
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, app_security
AS $$
DECLARE
  v_old TEXT := UPPER(TRIM(COALESCE(p_old_serial, '')));
  v_new TEXT := UPPER(TRIM(COALESCE(p_new_serial, '')));
  v_tenant_id UUID;
  v_conflict_id UUID;
  v_has_data BOOLEAN := FALSE;
  v_old_ctrl public.license_controls%ROWTYPE;
  v_has_old_ctrl BOOLEAN := FALSE;
  v_linked_count INTEGER := 0;
BEGIN
  IF LENGTH(v_old) < 8 OR LENGTH(v_new) < 8 OR v_old = v_new THEN
    RAISE EXCEPTION 'INVALID_SERIALS';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.linked_device_grants
    WHERE employee_serial = v_new AND is_active = TRUE
  ) THEN
    RAISE EXCEPTION 'NEW_SERIAL_IS_ACTIVE_SUBORDINATE';
  END IF;

  SELECT id INTO v_tenant_id FROM public.tenants
  WHERE master_device_serial = v_old AND deleted_at IS NULL FOR UPDATE;
  IF v_tenant_id IS NULL THEN
    RAISE EXCEPTION 'OLD_MASTER_TENANT_NOT_FOUND';
  END IF;

  SELECT id INTO v_conflict_id FROM public.tenants
  WHERE master_device_serial = v_new AND id <> v_tenant_id AND deleted_at IS NULL LIMIT 1;

  IF v_conflict_id IS NOT NULL THEN
    SELECT (
      EXISTS (SELECT 1 FROM public.customers WHERE tenant_id = v_conflict_id)
      OR EXISTS (SELECT 1 FROM public.sessions WHERE tenant_id = v_conflict_id)
      OR EXISTS (SELECT 1 FROM public.lounge_invoices WHERE tenant_id = v_conflict_id)
      OR EXISTS (SELECT 1 FROM public.menu_items WHERE tenant_id = v_conflict_id)
      OR EXISTS (SELECT 1 FROM public.raw_ingredients WHERE tenant_id = v_conflict_id)
      OR EXISTS (SELECT 1 FROM public.expenses WHERE tenant_id = v_conflict_id)
      OR EXISTS (SELECT 1 FROM public.salary_records WHERE tenant_id = v_conflict_id)
      OR EXISTS (SELECT 1 FROM public.tournaments WHERE tenant_id = v_conflict_id)
      OR EXISTS (SELECT 1 FROM public.journal_entries WHERE tenant_id = v_conflict_id)
      OR EXISTS (SELECT 1 FROM public.users WHERE tenant_id = v_conflict_id)
      OR EXISTS (SELECT 1 FROM public.linked_device_grants WHERE tenant_id = v_conflict_id AND is_active = TRUE)
    ) INTO v_has_data;

    IF v_has_data THEN
      RAISE EXCEPTION 'NEW_SERIAL_ALREADY_HAS_DATA';
    END IF;

    UPDATE public.tenants
    SET master_device_serial = '__REPLACED__' || v_new || '__' || SUBSTRING(v_conflict_id::text, 1, 8),
        license_status = 'suspended',
        deleted_at = NOW(),
        updated_at = NOW()
    WHERE id = v_conflict_id;
  END IF;

  UPDATE public.tenants SET master_device_serial = v_new, updated_at = NOW() WHERE id = v_tenant_id;

  -- Immediately revoke old device_id JWT & enroll fresh Master row for new hardware
  UPDATE public.tenant_devices
  SET is_active = FALSE, is_master = FALSE, bound_public_key = NULL, deleted_at = NOW(), updated_at = NOW()
  WHERE tenant_id = v_tenant_id AND device_serial = v_old;

  INSERT INTO public.tenant_devices (
    tenant_id, device_serial, bound_public_key, device_label,
    platform, role, is_master, is_active, deleted_at, updated_at
  ) VALUES (
    v_tenant_id, v_new, NULL, 'الجهاز الرئيسي',
    CASE WHEN v_new LIKE 'CP-AND-%' THEN 'android' ELSE 'windows' END,
    'owner', TRUE, TRUE, NULL, NOW()
  )
  ON CONFLICT (tenant_id, device_serial) DO UPDATE SET
    is_master = TRUE,
    is_active = TRUE,
    bound_public_key = NULL,
    deleted_at = NULL,
    updated_at = NOW();

  UPDATE public.linked_device_grants
  SET master_serial = v_new, updated_at = NOW()
  WHERE tenant_id = v_tenant_id AND master_serial = v_old;
  GET DIAGNOSTICS v_linked_count = ROW_COUNT;

  UPDATE public.device_link_requests
  SET status = 'cancelled', updated_at = NOW()
  WHERE tenant_id = v_tenant_id AND status = 'pending';

  SELECT * INTO v_old_ctrl FROM public.license_controls WHERE device_serial = v_old LIMIT 1;
  v_has_old_ctrl := FOUND;

  IF v_has_old_ctrl THEN
    -- Preserve original license status (do NOT silently reactivate suspended/revoked!)
    INSERT INTO public.license_controls (
      device_serial, tenant_id, business_name, status, base_expires_at,
      override_expires_at, adjust_days, max_devices, reason, updated_at
    ) VALUES (
      v_new, v_tenant_id, v_old_ctrl.business_name, v_old_ctrl.status, v_old_ctrl.base_expires_at,
      v_old_ctrl.override_expires_at, v_old_ctrl.adjust_days, v_old_ctrl.max_devices, v_old_ctrl.reason, NOW()
    )
    ON CONFLICT (device_serial) DO UPDATE SET
      tenant_id = EXCLUDED.tenant_id,
      business_name = EXCLUDED.business_name,
      status = EXCLUDED.status,
      base_expires_at = EXCLUDED.base_expires_at,
      override_expires_at = EXCLUDED.override_expires_at,
      adjust_days = EXCLUDED.adjust_days,
      max_devices = EXCLUDED.max_devices,
      reason = EXCLUDED.reason,
      updated_at = NOW();

    UPDATE public.tenants
    SET license_status = v_old_ctrl.status, max_devices = v_old_ctrl.max_devices, updated_at = NOW()
    WHERE id = v_tenant_id;
  END IF;

  INSERT INTO public.license_controls (device_serial, tenant_id, status, reason, updated_at)
  VALUES (v_old, NULL, 'revoked', p_reason, NOW())
  ON CONFLICT (device_serial) DO UPDATE SET
    tenant_id = NULL,
    status = 'revoked',
    reason = p_reason,
    updated_at = NOW();

  INSERT INTO public.audit_logs (tenant_id, action, severity, entity_type, entity_id, summary)
  VALUES (v_tenant_id, 'master_serial_replaced', 'critical', 'tenant', v_tenant_id::text, 'Replaced ' || v_old || ' -> ' || v_new || ' (' || p_reason || ')');

  RETURN jsonb_build_object(
    'status', 'replaced',
    'tenant_id', v_tenant_id,
    'old_serial', v_old,
    'new_serial', v_new,
    'preserved_license_status', CASE WHEN v_has_old_ctrl THEN v_old_ctrl.status ELSE 'active' END,
    'linked_devices_updated', v_linked_count,
    'server_now_utc', NOW()
  );
END;
$$;
REVOKE EXECUTE ON FUNCTION public.rpc_replace_master_serial(TEXT, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.rpc_replace_master_serial(TEXT, TEXT, TEXT) TO service_role;

-- ----------------------------------------------------------------------------
-- 6. Public Tournament Web RPC (`public_slug` ONLY — ZERO tenant_id leak!)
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

  SELECT COUNT(*) INTO v_approved
  FROM public.tournament_players p
  WHERE p.tournament_id = v_t.id
    AND p.deleted_at IS NULL
    AND p.approval_status = 'approved';

  RETURN jsonb_build_object(
    'public_slug', v_t.public_slug,
    'title', v_t.title,
    'mode', v_t.mode,
    'status', v_t.status,
    'entry_fee_piasters', v_t.entry_fee_piasters,
    'max_players', v_t.max_players,
    'is_registration_open', v_t.is_registration_open AND v_t.status = 'registration' AND v_approved < v_t.max_players,
    'prizes', v_t.prizes_json,
    'payment_methods', jsonb_build_object(
      'cash', COALESCE((v_t.payment_methods_json ->> 'cash')::boolean, TRUE),
      'instapay', COALESCE(v_t.payment_methods_json ->> 'instapay', ''),
      'wallet', COALESCE(v_t.payment_methods_json ->> 'wallet', '')
    ),
    'approved_players_count', v_approved,
    'server_now_utc', NOW()
  );
END;
$$;
REVOKE EXECUTE ON FUNCTION public.get_public_tournament(TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_public_tournament(TEXT) TO anon, authenticated, service_role;

NOTIFY pgrst, 'reload schema';
