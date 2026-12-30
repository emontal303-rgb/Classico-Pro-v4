-- ============================================================================
-- Classico Pro v4 — Migration 0003: Unexposed Security Schema, Live DB JWT
-- Helpers, Immutability Triggers & Cross-Tree Device Guards (Hardened)
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS app_security;

REVOKE ALL ON SCHEMA app_security FROM PUBLIC, anon;
GRANT USAGE ON SCHEMA app_security TO authenticated, service_role;

-- ----------------------------------------------------------------------------
-- 1. Server-Signed JWT Claim Helpers (Read app_metadata ONLY + Live DB checks)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION app_security.auth_tenant_id()
RETURNS UUID
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, app_security
AS $$
  SELECT NULLIF(TRIM(COALESCE(auth.jwt() -> 'app_metadata' ->> 'tenant_id', '')), '')::uuid;
$$;

CREATE OR REPLACE FUNCTION app_security.auth_device_id()
RETURNS UUID
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, app_security
AS $$
  SELECT NULLIF(TRIM(COALESCE(auth.jwt() -> 'app_metadata' ->> 'device_id', '')), '')::uuid;
$$;

CREATE OR REPLACE FUNCTION app_security.auth_device_serial()
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, app_security
AS $$
  SELECT UPPER(TRIM(COALESCE(auth.jwt() -> 'app_metadata' ->> 'device_serial', '')));
$$;

CREATE OR REPLACE FUNCTION app_security.auth_device_role()
RETURNS TEXT
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, app_security
AS $$
  SELECT LOWER(TRIM(COALESCE(auth.jwt() -> 'app_metadata' ->> 'device_role', '')));
$$;

CREATE OR REPLACE FUNCTION app_security.auth_branch_id()
RETURNS UUID
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, app_security
AS $$
  SELECT NULLIF(TRIM(COALESCE(auth.jwt() -> 'app_metadata' ->> 'branch_id', '')), '')::uuid;
$$;

-- Verifies device is active in Postgres (blocks revoked devices immediately).
CREATE OR REPLACE FUNCTION app_security.auth_is_active_device()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, app_security
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.tenant_devices td
    JOIN public.tenants t ON t.id = td.tenant_id
    WHERE td.id = app_security.auth_device_id()
      AND td.tenant_id = app_security.auth_tenant_id()
      AND td.is_active = TRUE
      AND td.deleted_at IS NULL
      AND t.deleted_at IS NULL
      AND t.license_status = 'active'
  );
$$;

-- Re-checks live `tenant_devices.is_master` (closes 15-min JWT demotion window).
CREATE OR REPLACE FUNCTION app_security.auth_is_master()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, app_security
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.tenant_devices td
    JOIN public.tenants t ON t.id = td.tenant_id
    WHERE td.id = app_security.auth_device_id()
      AND td.tenant_id = app_security.auth_tenant_id()
      AND td.is_master = TRUE
      AND td.is_active = TRUE
      AND td.deleted_at IS NULL
      AND t.deleted_at IS NULL
      AND t.license_status = 'active'
  );
$$;

-- Non-viewer check for safe signal broadcasts and append-only audit logs.
CREATE OR REPLACE FUNCTION app_security.auth_can_write_operational()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, app_security
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.tenant_devices td
    JOIN public.tenants t ON t.id = td.tenant_id
    WHERE td.id = app_security.auth_device_id()
      AND td.tenant_id = app_security.auth_tenant_id()
      AND td.is_active = TRUE
      AND td.deleted_at IS NULL
      AND t.deleted_at IS NULL
      AND t.license_status = 'active'
      AND (td.is_master = TRUE OR td.role <> 'viewer')
  );
$$;

-- Enforces branch scoping when subordinate is pinned to a branch.
CREATE OR REPLACE FUNCTION app_security.auth_branch_allowed(p_branch_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, app_security
AS $$
  SELECT
    app_security.auth_is_master()
    OR app_security.auth_branch_id() IS NULL
    OR p_branch_id = app_security.auth_branch_id();
$$;

-- Server-side RBAC check against live `tenant_devices.permissions_json`.
-- Safe against malformed non-boolean values; enforces `level` strictly when present.
CREATE OR REPLACE FUNCTION app_security.auth_has_permission(
  p_module TEXT,
  p_action TEXT DEFAULT 'view'
)
RETURNS BOOLEAN
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, app_security
AS $$
DECLARE
  v_device public.tenant_devices%ROWTYPE;
  v_mod JSONB;
  v_level TEXT;
  v_flag BOOLEAN;
BEGIN
  IF NOT app_security.auth_is_active_device() THEN
    RETURN FALSE;
  END IF;

  SELECT * INTO v_device
  FROM public.tenant_devices
  WHERE id = app_security.auth_device_id()
    AND tenant_id = app_security.auth_tenant_id()
    AND is_active = TRUE
    AND deleted_at IS NULL
  LIMIT 1;

  IF NOT FOUND THEN
    RETURN FALSE;
  END IF;

  IF v_device.is_master = TRUE OR v_device.role IN ('owner', 'admin') THEN
    RETURN TRUE;
  END IF;

  v_mod := v_device.permissions_json -> 'modules' -> p_module;
  IF v_mod IS NULL OR jsonb_typeof(v_mod) <> 'object' THEN
    RETURN FALSE;
  END IF;

  IF jsonb_typeof(v_mod -> 'level') = 'string' THEN
    v_level := LOWER(TRIM(v_mod ->> 'level'));
    IF p_action = 'view' THEN
      RETURN v_level IN ('view', 'full');
    ELSIF p_action IN ('edit', 'write', 'delete', 'full') THEN
      RETURN v_level = 'full';
    END IF;
    RETURN FALSE;
  END IF;

  IF p_action = 'view' AND jsonb_typeof(v_mod -> 'view') = 'boolean' THEN
    v_flag := (v_mod ->> 'view')::boolean;
    RETURN v_flag;
  ELSIF p_action IN ('edit', 'write', 'delete', 'full') AND jsonb_typeof(v_mod -> 'edit') = 'boolean' THEN
    v_flag := (v_mod ->> 'edit')::boolean;
    RETURN v_flag;
  END IF;

  RETURN FALSE;
END;
$$;

REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA app_security FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION app_security.auth_tenant_id() TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION app_security.auth_device_id() TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION app_security.auth_device_serial() TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION app_security.auth_device_role() TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION app_security.auth_branch_id() TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION app_security.auth_is_active_device() TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION app_security.auth_is_master() TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION app_security.auth_can_write_operational() TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION app_security.auth_branch_allowed(UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION app_security.auth_has_permission(TEXT, TEXT) TO authenticated, service_role;

-- ----------------------------------------------------------------------------
-- 2. Trigger Helpers (Not Callable Over REST RPC)
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION app_security.touch_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public, app_security
AS $$
BEGIN
  NEW.updated_at := NOW();
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION app_security.prevent_immutable_mutation()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public, app_security
AS $$
BEGIN
  RAISE EXCEPTION 'IMMUTABLE_RECORD: Table % is append-only; use a reversal entry instead.', TG_TABLE_NAME;
END;
$$;

-- Prevent reassigning an already-linked employee_serial across tenant trees
CREATE OR REPLACE FUNCTION app_security.guard_linked_device_master()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public, app_security
AS $$
BEGIN
  IF (OLD.master_serial IS DISTINCT FROM NEW.master_serial
      OR OLD.tenant_id IS DISTINCT FROM NEW.tenant_id)
     AND current_user IN ('anon', 'authenticated') THEN
    RAISE EXCEPTION 'DEVICE_ALREADY_LINKED: Unlink this device from its current owner first.';
  END IF;
  RETURN NEW;
END;
$$;

-- Block linking a serial that is already registered as a standalone Master
CREATE OR REPLACE FUNCTION app_security.guard_linked_not_master()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public, app_security
AS $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.tenants t
    WHERE UPPER(TRIM(t.master_device_serial)) = UPPER(TRIM(NEW.employee_serial))
      AND t.deleted_at IS NULL
  ) THEN
    RAISE EXCEPTION 'SERIAL_IS_MASTER: This serial is already a Master tenant and cannot be linked as subordinate.';
  END IF;
  RETURN NEW;
END;
$$;

-- Block creating/updating a standalone Master tenant for an already-linked subordinate
CREATE OR REPLACE FUNCTION app_security.guard_tenant_not_linked()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public, app_security
AS $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM public.linked_device_grants g
    WHERE UPPER(TRIM(g.employee_serial)) = UPPER(TRIM(NEW.master_device_serial))
      AND g.is_active = TRUE
  ) THEN
    RAISE EXCEPTION 'SERIAL_IS_LINKED: This serial is actively linked under another Master tenant.';
  END IF;
  RETURN NEW;
END;
$$;

-- Enforce tenant max_devices quota atomically (row lock prevents race!).
CREATE OR REPLACE FUNCTION app_security.enforce_max_devices_limit()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, app_security
AS $$
DECLARE
  v_max INTEGER;
  v_active_count INTEGER;
BEGIN
  IF NEW.is_active = FALSE THEN
    RETURN NEW;
  END IF;

  SELECT max_devices INTO v_max
  FROM public.tenants
  WHERE id = NEW.tenant_id
  FOR UPDATE;

  v_max := COALESCE(v_max, 10);

  SELECT COUNT(*) INTO v_active_count
  FROM public.linked_device_grants
  WHERE tenant_id = NEW.tenant_id
    AND is_active = TRUE
    AND employee_serial <> NEW.employee_serial;

  -- +1 counts the Master device itself
  IF (v_active_count + 1) >= v_max THEN
    RAISE EXCEPTION 'MAX_DEVICES_REACHED: Tenant device limit (%) exceeded.', v_max;
  END IF;

  RETURN NEW;
END;
$$;

-- Keep Double-Entry journal entries strictly balanced on commit (deferred)
CREATE OR REPLACE FUNCTION app_security.verify_journal_balanced()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, app_security
AS $$
DECLARE
  v_sum BIGINT;
  v_entry_id UUID := COALESCE(NEW.journal_entry_id, OLD.journal_entry_id);
BEGIN
  SELECT COALESCE(SUM(amount_piasters), 0) INTO v_sum
  FROM public.journal_lines
  WHERE journal_entry_id = v_entry_id;

  IF v_sum <> 0 THEN
    RAISE EXCEPTION 'UNBALANCED_JOURNAL_ENTRY: Entry % sums to % piasters (must be 0).', v_entry_id, v_sum;
  END IF;
  RETURN NULL;
END;
$$;

REVOKE EXECUTE ON FUNCTION app_security.touch_updated_at() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION app_security.prevent_immutable_mutation() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION app_security.guard_linked_device_master() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION app_security.guard_linked_not_master() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION app_security.guard_tenant_not_linked() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION app_security.enforce_max_devices_limit() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION app_security.verify_journal_balanced() FROM PUBLIC, anon, authenticated;

-- Attach updated_at triggers to MUTABLE tables only (never append-only tables!)
DO $$
DECLARE
  tbl TEXT;
BEGIN
  FOREACH tbl IN ARRAY ARRAY[
    'tenants', 'branches', 'tenant_devices', 'users',
    'device_pricing_types', 'gaming_devices', 'sessions', 'session_orders',
    'raw_ingredients', 'menu_items', 'recipes', 'recipe_items',
    'customers', 'lounge_invoices', 'lounge_invoice_items',
    'ledger_accounts', 'daily_financial_summaries',
    'expenses', 'salary_records', 'tournaments', 'tournament_players',
    'tournament_matches', 'license_controls',
    'linked_device_grants', 'device_link_requests'
  ] LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS trg_touch_updated_at_%I ON public.%I;', tbl, tbl);
    EXECUTE format(
      'CREATE TRIGGER trg_touch_updated_at_%I BEFORE UPDATE ON public.%I FOR EACH ROW EXECUTE FUNCTION app_security.touch_updated_at();',
      tbl, tbl
    );
  END LOOP;
END $$;

-- Attach immutability triggers to ALL append-only ledgers, payments, idempotency & audit log
CREATE TRIGGER trg_audit_logs_immutable
  BEFORE UPDATE OR DELETE ON public.audit_logs
  FOR EACH ROW EXECUTE FUNCTION app_security.prevent_immutable_mutation();

CREATE TRIGGER trg_journal_entries_immutable
  BEFORE UPDATE OR DELETE ON public.journal_entries
  FOR EACH ROW EXECUTE FUNCTION app_security.prevent_immutable_mutation();

CREATE TRIGGER trg_journal_lines_immutable
  BEFORE UPDATE OR DELETE ON public.journal_lines
  FOR EACH ROW EXECUTE FUNCTION app_security.prevent_immutable_mutation();

CREATE TRIGGER trg_stock_movements_immutable
  BEFORE UPDATE OR DELETE ON public.stock_movements
  FOR EACH ROW EXECUTE FUNCTION app_security.prevent_immutable_mutation();

CREATE TRIGGER trg_customer_ledger_immutable
  BEFORE UPDATE OR DELETE ON public.customer_ledger
  FOR EACH ROW EXECUTE FUNCTION app_security.prevent_immutable_mutation();

CREATE TRIGGER trg_tournament_payments_immutable
  BEFORE UPDATE OR DELETE ON public.tournament_payments
  FOR EACH ROW EXECUTE FUNCTION app_security.prevent_immutable_mutation();

CREATE TRIGGER trg_processed_mutations_immutable
  BEFORE UPDATE OR DELETE ON public.processed_mutations
  FOR EACH ROW EXECUTE FUNCTION app_security.prevent_immutable_mutation();

-- Attach cross-tree & quota guards
CREATE TRIGGER trg_guard_linked_device_master
  BEFORE UPDATE ON public.linked_device_grants
  FOR EACH ROW EXECUTE FUNCTION app_security.guard_linked_device_master();

CREATE TRIGGER trg_guard_linked_not_master
  BEFORE INSERT OR UPDATE ON public.linked_device_grants
  FOR EACH ROW EXECUTE FUNCTION app_security.guard_linked_not_master();

CREATE TRIGGER trg_guard_tenant_not_linked
  BEFORE INSERT OR UPDATE OF master_device_serial ON public.tenants
  FOR EACH ROW EXECUTE FUNCTION app_security.guard_tenant_not_linked();

CREATE TRIGGER trg_enforce_max_devices_limit
  BEFORE INSERT OR UPDATE ON public.linked_device_grants
  FOR EACH ROW EXECUTE FUNCTION app_security.enforce_max_devices_limit();

CREATE CONSTRAINT TRIGGER trg_verify_journal_balanced
  AFTER INSERT OR UPDATE OR DELETE ON public.journal_lines
  DEFERRABLE INITIALLY DEFERRED
  FOR EACH ROW EXECUTE FUNCTION app_security.verify_journal_balanced();
