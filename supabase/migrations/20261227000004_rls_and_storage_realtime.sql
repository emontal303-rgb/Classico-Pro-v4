-- ============================================================================
-- Classico Pro v4 — Migration 0004: Strict Tenant- & Branch-Isolated RLS,
-- Column-Level Security, Server-Side RBAC & Private Realtime/Storage
-- ============================================================================

REVOKE ALL ON ALL TABLES IN SCHEMA public FROM anon;
REVOKE ALL ON ALL TABLES IN SCHEMA public FROM PUBLIC;

-- Enable Row Level Security on EVERY public table
ALTER TABLE public.tenants ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.branches ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tenant_devices ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.users ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.device_pricing_types ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.gaming_devices ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.session_orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.raw_ingredients ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.menu_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.recipes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.recipe_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.stock_movements ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.customers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.lounge_invoices ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.lounge_invoice_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.customer_ledger ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ledger_accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.journal_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.journal_lines ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.daily_financial_summaries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.expenses ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.salary_records ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tournaments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tournament_players ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tournament_matches ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tournament_payments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.license_controls ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.linked_device_grants ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.device_link_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.processed_mutations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;

-- Base privileges (tightened below with column-level GRANTs & strict RLS)
GRANT SELECT, INSERT, UPDATE ON ALL TABLES IN SCHEMA public TO authenticated;

-- Prevent self-elevation on `tenants` (fixes S2-C1): Master may edit branding/settings ONLY!
REVOKE INSERT, UPDATE, DELETE ON public.tenants FROM authenticated;
GRANT UPDATE (
  business_name, logo_object_key, logo_content_hash,
  multi_branch_enabled, page_visibility_json, settings_json
) ON public.tenants TO authenticated;

-- Hide password_hash & pin_hash from direct authenticated SELECT (fixes S2-H1 offline brute force!)
REVOKE SELECT ON public.users FROM authenticated;
GRANT SELECT (
  id, tenant_id, branch_id, username, display_name, role,
  base_salary_piasters, salary_cycle, permissions_json,
  is_active, is_protected_admin, joined_at, legacy_id,
  created_at, updated_at, deleted_at
) ON public.users TO authenticated;

-- Licensing tables are writable strictly via Edge Functions / RPCs (`service_role`)
REVOKE INSERT, UPDATE, DELETE ON public.license_controls FROM authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.linked_device_grants FROM authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.device_link_requests FROM authenticated;

-- Immutable / append-only tables disallow UPDATE and DELETE
REVOKE UPDATE, DELETE ON public.processed_mutations FROM authenticated;
REVOKE UPDATE, DELETE ON public.audit_logs FROM authenticated;
REVOKE UPDATE, DELETE ON public.journal_entries FROM authenticated;
REVOKE UPDATE, DELETE ON public.journal_lines FROM authenticated;
REVOKE UPDATE, DELETE ON public.stock_movements FROM authenticated;
REVOKE UPDATE, DELETE ON public.customer_ledger FROM authenticated;
REVOKE UPDATE, DELETE ON public.tournament_payments FROM authenticated;

-- ----------------------------------------------------------------------------
-- 1. Tenants & Devices Policies
-- ----------------------------------------------------------------------------
CREATE POLICY tenants_select_own ON public.tenants
  FOR SELECT TO authenticated
  USING (id = (SELECT app_security.auth_tenant_id()) AND (SELECT app_security.auth_is_active_device()));

CREATE POLICY tenants_update_master ON public.tenants
  FOR UPDATE TO authenticated
  USING (id = (SELECT app_security.auth_tenant_id()) AND (SELECT app_security.auth_is_master()))
  WITH CHECK (id = (SELECT app_security.auth_tenant_id()) AND (SELECT app_security.auth_is_master()));

CREATE POLICY tenant_devices_select_own ON public.tenant_devices
  FOR SELECT TO authenticated
  USING (
    tenant_id = (SELECT app_security.auth_tenant_id())
    AND (SELECT app_security.auth_is_active_device())
    AND (
      id = (SELECT app_security.auth_device_id())
      OR (SELECT app_security.auth_is_master())
      OR (SELECT app_security.auth_has_permission('settings_subscription', 'view'))
    )
  );

CREATE POLICY tenant_devices_update_master ON public.tenant_devices
  FOR UPDATE TO authenticated
  USING (tenant_id = (SELECT app_security.auth_tenant_id()) AND (SELECT app_security.auth_is_master()))
  WITH CHECK (tenant_id = (SELECT app_security.auth_tenant_id()));

CREATE POLICY license_controls_select_own ON public.license_controls
  FOR SELECT TO authenticated
  USING (tenant_id = (SELECT app_security.auth_tenant_id()) AND (SELECT app_security.auth_is_active_device()));

CREATE POLICY linked_grants_select_own ON public.linked_device_grants
  FOR SELECT TO authenticated
  USING (
    tenant_id = (SELECT app_security.auth_tenant_id())
    AND (SELECT app_security.auth_is_active_device())
    AND (
      UPPER(TRIM(employee_serial)) = (SELECT app_security.auth_device_serial())
      OR (SELECT app_security.auth_is_master())
      OR (SELECT app_security.auth_has_permission('settings_subscription', 'view'))
    )
  );

CREATE POLICY link_requests_select_master ON public.device_link_requests
  FOR SELECT TO authenticated
  USING (tenant_id = (SELECT app_security.auth_tenant_id()) AND (SELECT app_security.auth_is_master()));

-- ----------------------------------------------------------------------------
-- 2. Sensitive Admin / HR / Branch-Scoped Tables (RBAC on SELECT + INSERT + UPDATE)
-- ----------------------------------------------------------------------------
DO $$
DECLARE
  pair RECORD;
BEGIN
  FOR pair IN SELECT * FROM (VALUES
    ('branches', 'settings_system', FALSE),
    ('users', 'settings_staff', TRUE),
    ('device_pricing_types', 'settings_identity', FALSE),
    ('salary_records', 'settings_salaries', TRUE),
    ('expenses', 'expenses', TRUE)
  ) AS t(tbl, perm, has_branch)
  LOOP
    IF pair.has_branch THEN
      EXECUTE format(
        'CREATE POLICY %I ON public.%I FOR SELECT TO authenticated USING (tenant_id = (SELECT app_security.auth_tenant_id()) AND (SELECT app_security.auth_has_permission(%L, ''view'')) AND app_security.auth_branch_allowed(branch_id));',
        pair.tbl || '_select_perm', pair.tbl, pair.perm
      );
      EXECUTE format(
        'CREATE POLICY %I ON public.%I FOR INSERT TO authenticated WITH CHECK (tenant_id = (SELECT app_security.auth_tenant_id()) AND (SELECT app_security.auth_has_permission(%L, ''edit'')) AND app_security.auth_branch_allowed(branch_id));',
        pair.tbl || '_insert_perm', pair.tbl, pair.perm
      );
      EXECUTE format(
        'CREATE POLICY %I ON public.%I FOR UPDATE TO authenticated USING (tenant_id = (SELECT app_security.auth_tenant_id()) AND (SELECT app_security.auth_has_permission(%L, ''edit'')) AND app_security.auth_branch_allowed(branch_id)) WITH CHECK (tenant_id = (SELECT app_security.auth_tenant_id()) AND app_security.auth_branch_allowed(branch_id));',
        pair.tbl || '_update_perm', pair.tbl, pair.perm
      );
    ELSE
      EXECUTE format(
        'CREATE POLICY %I ON public.%I FOR SELECT TO authenticated USING (tenant_id = (SELECT app_security.auth_tenant_id()) AND (SELECT app_security.auth_is_active_device()));',
        pair.tbl || '_select_tenant', pair.tbl
      );
      EXECUTE format(
        'CREATE POLICY %I ON public.%I FOR INSERT TO authenticated WITH CHECK (tenant_id = (SELECT app_security.auth_tenant_id()) AND (SELECT app_security.auth_has_permission(%L, ''edit'')));',
        pair.tbl || '_insert_perm', pair.tbl, pair.perm
      );
      EXECUTE format(
        'CREATE POLICY %I ON public.%I FOR UPDATE TO authenticated USING (tenant_id = (SELECT app_security.auth_tenant_id()) AND (SELECT app_security.auth_has_permission(%L, ''edit''))) WITH CHECK (tenant_id = (SELECT app_security.auth_tenant_id()));',
        pair.tbl || '_update_perm', pair.tbl, pair.perm
      );
    END IF;
  END LOOP;
END $$;

-- ----------------------------------------------------------------------------
-- 3. Operational POS, Inventory, Customers & Tournament Tables
-- ----------------------------------------------------------------------------
DO $$
DECLARE
  pair RECORD;
BEGIN
  FOR pair IN SELECT * FROM (VALUES
    ('gaming_devices', 'monitoring', TRUE),
    ('sessions', 'monitoring', TRUE),
    ('session_orders', 'monitoring', FALSE),
    ('raw_ingredients', 'menu', TRUE),
    ('menu_items', 'menu', FALSE),
    ('recipes', 'menu', FALSE),
    ('recipe_items', 'menu', FALSE),
    ('customers', 'customers', FALSE),
    ('lounge_invoices', 'lounge', TRUE),
    ('lounge_invoice_items', 'lounge', FALSE),
    ('ledger_accounts', 'settings_reports', FALSE),
    ('daily_financial_summaries', 'settings_reports', TRUE),
    ('tournaments', 'monitoring', TRUE),
    ('tournament_players', 'monitoring', FALSE),
    ('tournament_matches', 'monitoring', FALSE)
  ) AS t(tbl, perm, has_branch)
  LOOP
    IF pair.has_branch THEN
      EXECUTE format(
        'CREATE POLICY %I ON public.%I FOR SELECT TO authenticated USING (tenant_id = (SELECT app_security.auth_tenant_id()) AND (SELECT app_security.auth_has_permission(%L, ''view'')) AND app_security.auth_branch_allowed(branch_id));',
        pair.tbl || '_select_perm', pair.tbl, pair.perm
      );
      EXECUTE format(
        'CREATE POLICY %I ON public.%I FOR INSERT TO authenticated WITH CHECK (tenant_id = (SELECT app_security.auth_tenant_id()) AND (SELECT app_security.auth_has_permission(%L, ''edit'')) AND app_security.auth_branch_allowed(branch_id));',
        pair.tbl || '_insert_perm', pair.tbl, pair.perm
      );
      EXECUTE format(
        'CREATE POLICY %I ON public.%I FOR UPDATE TO authenticated USING (tenant_id = (SELECT app_security.auth_tenant_id()) AND (SELECT app_security.auth_has_permission(%L, ''edit'')) AND app_security.auth_branch_allowed(branch_id)) WITH CHECK (tenant_id = (SELECT app_security.auth_tenant_id()) AND app_security.auth_branch_allowed(branch_id));',
        pair.tbl || '_update_perm', pair.tbl, pair.perm
      );
    ELSE
      EXECUTE format(
        'CREATE POLICY %I ON public.%I FOR SELECT TO authenticated USING (tenant_id = (SELECT app_security.auth_tenant_id()) AND (SELECT app_security.auth_has_permission(%L, ''view'')));',
        pair.tbl || '_select_perm', pair.tbl, pair.perm
      );
      EXECUTE format(
        'CREATE POLICY %I ON public.%I FOR INSERT TO authenticated WITH CHECK (tenant_id = (SELECT app_security.auth_tenant_id()) AND (SELECT app_security.auth_has_permission(%L, ''edit'')));',
        pair.tbl || '_insert_perm', pair.tbl, pair.perm
      );
      EXECUTE format(
        'CREATE POLICY %I ON public.%I FOR UPDATE TO authenticated USING (tenant_id = (SELECT app_security.auth_tenant_id()) AND (SELECT app_security.auth_has_permission(%L, ''edit''))) WITH CHECK (tenant_id = (SELECT app_security.auth_tenant_id()));',
        pair.tbl || '_update_perm', pair.tbl, pair.perm
      );
    END IF;
  END LOOP;
END $$;

-- ----------------------------------------------------------------------------
-- 4. Append-Only Ledgers, Tournament Payments, Idempotency & Audit Logs
--    (Read-only `viewer` devices CANNOT insert financial/stock/audit rows!)
-- ----------------------------------------------------------------------------
CREATE POLICY tournament_payments_select_perm ON public.tournament_payments
  FOR SELECT TO authenticated
  USING (tenant_id = (SELECT app_security.auth_tenant_id()) AND (SELECT app_security.auth_has_permission('monitoring', 'view')));
CREATE POLICY tournament_payments_insert_perm ON public.tournament_payments
  FOR INSERT TO authenticated
  WITH CHECK (tenant_id = (SELECT app_security.auth_tenant_id()) AND (SELECT app_security.auth_has_permission('monitoring', 'edit')));

CREATE POLICY stock_movements_select_perm ON public.stock_movements
  FOR SELECT TO authenticated
  USING (
    tenant_id = (SELECT app_security.auth_tenant_id())
    AND (SELECT app_security.auth_has_permission('menu', 'view'))
    AND app_security.auth_branch_allowed(branch_id)
  );
CREATE POLICY stock_movements_insert_perm ON public.stock_movements
  FOR INSERT TO authenticated
  WITH CHECK (
    tenant_id = (SELECT app_security.auth_tenant_id())
    AND app_security.auth_branch_allowed(branch_id)
    AND (
      (SELECT app_security.auth_has_permission('menu', 'edit'))
      OR (SELECT app_security.auth_has_permission('monitoring', 'edit'))
      OR (SELECT app_security.auth_has_permission('lounge', 'edit'))
      OR (SELECT app_security.auth_has_permission('expenses', 'edit'))
    )
  );

CREATE POLICY customer_ledger_select_perm ON public.customer_ledger
  FOR SELECT TO authenticated
  USING (
    tenant_id = (SELECT app_security.auth_tenant_id())
    AND (SELECT app_security.auth_has_permission('customers', 'view'))
    AND app_security.auth_branch_allowed(branch_id)
  );
CREATE POLICY customer_ledger_insert_perm ON public.customer_ledger
  FOR INSERT TO authenticated
  WITH CHECK (
    tenant_id = (SELECT app_security.auth_tenant_id())
    AND app_security.auth_branch_allowed(branch_id)
    AND (
      (SELECT app_security.auth_has_permission('customers', 'edit'))
      OR (SELECT app_security.auth_has_permission('monitoring', 'edit'))
      OR (SELECT app_security.auth_has_permission('lounge', 'edit'))
    )
  );

CREATE POLICY journal_entries_select_perm ON public.journal_entries
  FOR SELECT TO authenticated
  USING (
    tenant_id = (SELECT app_security.auth_tenant_id())
    AND (
      (SELECT app_security.auth_has_permission('settings_reports', 'view'))
      OR (SELECT app_security.auth_has_permission('settings_journal', 'view'))
      OR (SELECT app_security.auth_has_permission('settings_analytics', 'view'))
    )
    AND app_security.auth_branch_allowed(branch_id)
  );
CREATE POLICY journal_entries_insert_perm ON public.journal_entries
  FOR INSERT TO authenticated
  WITH CHECK (
    tenant_id = (SELECT app_security.auth_tenant_id())
    AND app_security.auth_branch_allowed(branch_id)
    AND (SELECT app_security.auth_can_write_operational())
  );

CREATE POLICY journal_lines_select_perm ON public.journal_lines
  FOR SELECT TO authenticated
  USING (
    tenant_id = (SELECT app_security.auth_tenant_id())
    AND (
      (SELECT app_security.auth_has_permission('settings_reports', 'view'))
      OR (SELECT app_security.auth_has_permission('settings_journal', 'view'))
      OR (SELECT app_security.auth_has_permission('settings_analytics', 'view'))
    )
  );
CREATE POLICY journal_lines_insert_perm ON public.journal_lines
  FOR INSERT TO authenticated
  WITH CHECK (
    tenant_id = (SELECT app_security.auth_tenant_id())
    AND (SELECT app_security.auth_can_write_operational())
  );

CREATE POLICY audit_logs_select_perm ON public.audit_logs
  FOR SELECT TO authenticated
  USING (
    tenant_id = (SELECT app_security.auth_tenant_id())
    AND (SELECT app_security.auth_has_permission('settings_activity', 'view'))
    AND app_security.auth_branch_allowed(branch_id)
  );
CREATE POLICY audit_logs_insert_writer ON public.audit_logs
  FOR INSERT TO authenticated
  WITH CHECK (
    tenant_id = (SELECT app_security.auth_tenant_id())
    AND (SELECT app_security.auth_can_write_operational())
  );

CREATE POLICY processed_mutations_select_own ON public.processed_mutations
  FOR SELECT TO authenticated
  USING (tenant_id = (SELECT app_security.auth_tenant_id()) AND (SELECT app_security.auth_is_active_device()));

CREATE POLICY processed_mutations_insert_writer ON public.processed_mutations
  FOR INSERT TO authenticated
  WITH CHECK (tenant_id = (SELECT app_security.auth_tenant_id()) AND (SELECT app_security.auth_can_write_operational()));

-- ----------------------------------------------------------------------------
-- 5. Private Realtime Broadcast Authorization (`tenant:<tenant_id>`)
-- ----------------------------------------------------------------------------
DROP POLICY IF EXISTS "classico_tenant_broadcast_select" ON realtime.messages;
DROP POLICY IF EXISTS "classico_tenant_broadcast_insert" ON realtime.messages;

CREATE POLICY "classico_tenant_broadcast_select"
  ON realtime.messages
  FOR SELECT
  TO authenticated
  USING (
    realtime.messages.extension = 'broadcast'
    AND (SELECT realtime.topic()) = ('tenant:' || (SELECT app_security.auth_tenant_id())::text)
    AND (SELECT app_security.auth_is_active_device())
  );

CREATE POLICY "classico_tenant_broadcast_insert"
  ON realtime.messages
  FOR INSERT
  TO authenticated
  WITH CHECK (
    realtime.messages.extension = 'broadcast'
    AND (SELECT realtime.topic()) = ('tenant:' || (SELECT app_security.auth_tenant_id())::text)
    AND (SELECT app_security.auth_can_write_operational())
  );

-- ----------------------------------------------------------------------------
-- 6. Private Storage Buckets & Tenant-Scoped Policies (`tenants/<tenant_id>/...`)
-- ----------------------------------------------------------------------------
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES
  ('tenant-media', 'tenant-media', FALSE, 1048576, ARRAY['image/webp', 'image/png']),
  ('tenant-backups', 'tenant-backups', FALSE, 10485760, ARRAY['application/gzip', 'application/octet-stream'])
ON CONFLICT (id) DO NOTHING;

DROP POLICY IF EXISTS "classico_storage_select_own" ON storage.objects;
DROP POLICY IF EXISTS "classico_storage_insert_own" ON storage.objects;
DROP POLICY IF EXISTS "classico_storage_update_own" ON storage.objects;
DROP POLICY IF EXISTS "classico_storage_delete_master" ON storage.objects;

CREATE POLICY "classico_storage_select_own"
  ON storage.objects
  FOR SELECT
  TO authenticated
  USING (
    bucket_id IN ('tenant-media', 'tenant-backups')
    AND (storage.foldername(name))[1] = 'tenants'
    AND (storage.foldername(name))[2] = (SELECT app_security.auth_tenant_id())::text
    AND (SELECT app_security.auth_is_active_device())
  );

CREATE POLICY "classico_storage_insert_own"
  ON storage.objects
  FOR INSERT
  TO authenticated
  WITH CHECK (
    bucket_id IN ('tenant-media', 'tenant-backups')
    AND (storage.foldername(name))[1] = 'tenants'
    AND (storage.foldername(name))[2] = (SELECT app_security.auth_tenant_id())::text
    AND (SELECT app_security.auth_is_active_device())
    AND (
      (bucket_id = 'tenant-backups' AND (SELECT app_security.auth_is_master()))
      OR (bucket_id = 'tenant-media' AND (SELECT app_security.auth_has_permission('settings_identity', 'edit')))
    )
  );

CREATE POLICY "classico_storage_update_own"
  ON storage.objects
  FOR UPDATE
  TO authenticated
  USING (
    bucket_id IN ('tenant-media', 'tenant-backups')
    AND (storage.foldername(name))[1] = 'tenants'
    AND (storage.foldername(name))[2] = (SELECT app_security.auth_tenant_id())::text
    AND (SELECT app_security.auth_is_active_device())
    AND (
      (bucket_id = 'tenant-backups' AND (SELECT app_security.auth_is_master()))
      OR (bucket_id = 'tenant-media' AND (SELECT app_security.auth_has_permission('settings_identity', 'edit')))
    )
  )
  WITH CHECK (
    bucket_id IN ('tenant-media', 'tenant-backups')
    AND (storage.foldername(name))[1] = 'tenants'
    AND (storage.foldername(name))[2] = (SELECT app_security.auth_tenant_id())::text
    AND (SELECT app_security.auth_is_active_device())
    AND (
      (bucket_id = 'tenant-backups' AND (SELECT app_security.auth_is_master()))
      OR (bucket_id = 'tenant-media' AND (SELECT app_security.auth_has_permission('settings_identity', 'edit')))
    )
  );

CREATE POLICY "classico_storage_delete_master"
  ON storage.objects
  FOR DELETE
  TO authenticated
  USING (
    bucket_id IN ('tenant-media', 'tenant-backups')
    AND (storage.foldername(name))[1] = 'tenants'
    AND (storage.foldername(name))[2] = (SELECT app_security.auth_tenant_id())::text
    AND (SELECT app_security.auth_is_master())
  );

NOTIFY pgrst, 'reload schema';
