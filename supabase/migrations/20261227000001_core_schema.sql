-- ============================================================================
-- Classico Pro v4 — Migration 0001: Greenfield Core Schema (Hardened)
-- 1:1 table/column match with Drift local schema (Sprint 3).
-- Money: integer piasters (BIGINT, x100). Quantities: NUMERIC(14,4) (g/ml/pcs).
-- Composite (tenant_id, id) FKs eliminate cross-tenant FK pollution.
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- ----------------------------------------------------------------------------
-- 1. Multi-Tenant Tree, Branches, Devices & Staff Users
-- ----------------------------------------------------------------------------
CREATE TABLE public.tenants (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_name TEXT NOT NULL DEFAULT 'Classico Pro',
  master_device_serial TEXT NOT NULL UNIQUE
    CHECK (master_device_serial = UPPER(TRIM(master_device_serial))),
  logo_object_key TEXT,
  logo_content_hash TEXT,
  license_status TEXT NOT NULL DEFAULT 'active'
    CHECK (license_status IN ('active', 'suspended', 'revoked')),
  max_devices INTEGER NOT NULL DEFAULT 10
    CHECK (max_devices >= 1 AND max_devices <= 50),
  multi_branch_enabled BOOLEAN NOT NULL DEFAULT FALSE,
  page_visibility_json JSONB NOT NULL DEFAULT '{}'::jsonb,
  settings_json JSONB NOT NULL DEFAULT '{}'::jsonb,
  legacy_machine_id TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ
);

CREATE TABLE public.branches (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  code TEXT NOT NULL DEFAULT 'MAIN',
  address TEXT,
  phone TEXT,
  is_main BOOLEAN NOT NULL DEFAULT FALSE,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  UNIQUE (tenant_id, id),
  UNIQUE (tenant_id, code)
);

CREATE UNIQUE INDEX uq_branches_one_main
  ON public.branches (tenant_id)
  WHERE is_main = TRUE AND deleted_at IS NULL;

CREATE TABLE public.tenant_devices (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  branch_id UUID,
  device_serial TEXT NOT NULL
    CHECK (device_serial = UPPER(TRIM(device_serial))),
  bound_public_key TEXT
    CHECK (bound_public_key IS NULL OR bound_public_key ~ '^[0-9a-f]{64}$'),
  device_label TEXT NOT NULL DEFAULT '',
  platform TEXT NOT NULL DEFAULT 'windows'
    CHECK (platform IN ('windows', 'android', 'macos', 'linux')),
  role TEXT NOT NULL DEFAULT 'cashier'
    CHECK (role IN ('owner', 'admin', 'manager', 'cashier', 'waiter', 'viewer')),
  is_master BOOLEAN NOT NULL DEFAULT FALSE,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  permissions_json JSONB NOT NULL DEFAULT '{}'::jsonb,
  last_seen_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  UNIQUE (tenant_id, id),
  UNIQUE (tenant_id, device_serial),
  FOREIGN KEY (tenant_id, branch_id) REFERENCES public.branches(tenant_id, id) ON DELETE SET NULL (branch_id)
);

CREATE TABLE public.users (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  branch_id UUID,
  username TEXT NOT NULL,
  display_name TEXT NOT NULL DEFAULT '',
  password_hash TEXT NOT NULL,
  pin_hash TEXT,
  role TEXT NOT NULL DEFAULT 'cashier'
    CHECK (role IN ('admin', 'manager', 'cashier', 'waiter')),
  base_salary_piasters BIGINT NOT NULL DEFAULT 0 CHECK (base_salary_piasters >= 0),
  salary_cycle TEXT NOT NULL DEFAULT 'monthly'
    CHECK (salary_cycle IN ('monthly', 'weekly')),
  permissions_json JSONB NOT NULL DEFAULT '{}'::jsonb,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  is_protected_admin BOOLEAN NOT NULL DEFAULT FALSE,
  joined_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  legacy_id TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  UNIQUE (tenant_id, id),
  UNIQUE (tenant_id, username),
  FOREIGN KEY (tenant_id, branch_id) REFERENCES public.branches(tenant_id, id) ON DELETE SET NULL (branch_id)
);

-- ----------------------------------------------------------------------------
-- 2. Gaming Rooms, Dynamic Pricing Types, Customers & Sessions
-- ----------------------------------------------------------------------------
CREATE TABLE public.device_pricing_types (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  hourly_rate_piasters BIGINT NOT NULL DEFAULT 0 CHECK (hourly_rate_piasters >= 0),
  category TEXT NOT NULL DEFAULT 'playstation'
    CHECK (category IN ('playstation', 'table', 'other')),
  sort_order INTEGER NOT NULL DEFAULT 0,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  UNIQUE (tenant_id, id)
);

CREATE TABLE public.gaming_devices (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  branch_id UUID,
  name TEXT NOT NULL,
  category TEXT NOT NULL DEFAULT 'playstation'
    CHECK (category IN ('playstation', 'billiard', 'ping_pong', 'other')),
  pricing_type_id UUID,
  hourly_rate_piasters BIGINT NOT NULL DEFAULT 0 CHECK (hourly_rate_piasters >= 0),
  sort_order INTEGER NOT NULL DEFAULT 0,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  legacy_id TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  UNIQUE (tenant_id, id),
  FOREIGN KEY (tenant_id, branch_id) REFERENCES public.branches(tenant_id, id) ON DELETE SET NULL (branch_id),
  FOREIGN KEY (tenant_id, pricing_type_id) REFERENCES public.device_pricing_types(tenant_id, id) ON DELETE SET NULL (pricing_type_id)
);

CREATE TABLE public.customers (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  phone TEXT,
  credit_limit_piasters BIGINT NOT NULL DEFAULT 0 CHECK (credit_limit_piasters >= 0),
  balance_piasters BIGINT NOT NULL DEFAULT 0,
  is_archived BOOLEAN NOT NULL DEFAULT FALSE,
  notes TEXT,
  legacy_id TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  UNIQUE (tenant_id, id)
);

CREATE TABLE public.sessions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  branch_id UUID,
  gaming_device_id UUID NOT NULL,
  gaming_device_name TEXT NOT NULL,
  pricing_type_id UUID,
  pricing_type_name TEXT NOT NULL DEFAULT '',
  status TEXT NOT NULL DEFAULT 'running'
    CHECK (status IN ('running', 'closed', 'transferred', 'voided')),
  start_time_utc TIMESTAMPTZ NOT NULL,
  end_time_utc TIMESTAMPTZ,
  used_seconds INTEGER NOT NULL DEFAULT 0 CHECK (used_seconds >= 0),
  hourly_rate_piasters BIGINT NOT NULL CHECK (hourly_rate_piasters >= 0),
  prepaid_seconds INTEGER NOT NULL DEFAULT 0 CHECK (prepaid_seconds >= 0),
  time_cost_piasters BIGINT NOT NULL DEFAULT 0 CHECK (time_cost_piasters >= 0),
  orders_total_piasters BIGINT NOT NULL DEFAULT 0 CHECK (orders_total_piasters >= 0),
  total_piasters BIGINT NOT NULL DEFAULT 0 CHECK (total_piasters >= 0),
  payment_status TEXT NOT NULL DEFAULT 'open'
    CHECK (payment_status IN ('open', 'cash', 'instapay', 'wallet', 'split', 'credit', 'transferred', 'voided')),
  customer_id UUID,
  processed_by_user_id UUID,
  origin_session_id UUID,
  destination_ref TEXT,
  notes TEXT,
  version INTEGER NOT NULL DEFAULT 1,
  legacy_id TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  CHECK (status NOT IN ('closed', 'transferred', 'voided') OR processed_by_user_id IS NOT NULL),
  UNIQUE (tenant_id, id),
  FOREIGN KEY (tenant_id, branch_id) REFERENCES public.branches(tenant_id, id) ON DELETE SET NULL (branch_id),
  FOREIGN KEY (tenant_id, gaming_device_id) REFERENCES public.gaming_devices(tenant_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (tenant_id, pricing_type_id) REFERENCES public.device_pricing_types(tenant_id, id) ON DELETE SET NULL (pricing_type_id),
  FOREIGN KEY (tenant_id, customer_id) REFERENCES public.customers(tenant_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (tenant_id, processed_by_user_id) REFERENCES public.users(tenant_id, id) ON DELETE RESTRICT
);

-- ----------------------------------------------------------------------------
-- 3. Inventory (g/ml/pcs), Menu Items, BOM Recipes & Immutable Stock Movements
-- ----------------------------------------------------------------------------
CREATE TABLE public.raw_ingredients (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  branch_id UUID,
  name TEXT NOT NULL,
  base_unit TEXT NOT NULL CHECK (base_unit IN ('g', 'ml', 'pcs')),
  current_qty NUMERIC(14, 4) NOT NULL DEFAULT 0,
  min_threshold NUMERIC(14, 4) NOT NULL DEFAULT 0,
  wac_cost_piasters_per_unit NUMERIC(14, 4) NOT NULL DEFAULT 0,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  UNIQUE (tenant_id, id),
  FOREIGN KEY (tenant_id, branch_id) REFERENCES public.branches(tenant_id, id) ON DELETE SET NULL (branch_id)
);

CREATE TABLE public.menu_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  category_key TEXT NOT NULL DEFAULT 'other',
  sale_price_piasters BIGINT NOT NULL DEFAULT 0 CHECK (sale_price_piasters >= 0),
  is_direct_stock BOOLEAN NOT NULL DEFAULT FALSE,
  direct_ingredient_id UUID,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  legacy_id TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  UNIQUE (tenant_id, id),
  FOREIGN KEY (tenant_id, direct_ingredient_id) REFERENCES public.raw_ingredients(tenant_id, id) ON DELETE SET NULL (direct_ingredient_id)
);

CREATE TABLE public.recipes (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  menu_item_id UUID NOT NULL UNIQUE,
  yield_qty NUMERIC(14, 4) NOT NULL DEFAULT 1 CHECK (yield_qty > 0),
  modifiers_json JSONB NOT NULL DEFAULT '[]'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  UNIQUE (tenant_id, id),
  FOREIGN KEY (tenant_id, menu_item_id) REFERENCES public.menu_items(tenant_id, id) ON DELETE CASCADE
);

CREATE TABLE public.recipe_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  recipe_id UUID NOT NULL,
  raw_ingredient_id UUID NOT NULL,
  qty_base_units NUMERIC(14, 4) NOT NULL CHECK (qty_base_units > 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  UNIQUE (recipe_id, raw_ingredient_id),
  FOREIGN KEY (tenant_id, recipe_id) REFERENCES public.recipes(tenant_id, id) ON DELETE CASCADE,
  FOREIGN KEY (tenant_id, raw_ingredient_id) REFERENCES public.raw_ingredients(tenant_id, id) ON DELETE RESTRICT
);

CREATE TABLE public.stock_movements (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  branch_id UUID,
  raw_ingredient_id UUID NOT NULL,
  movement_type TEXT NOT NULL
    CHECK (movement_type IN ('purchase', 'sale_deduction', 'void_reversal', 'waste', 'stocktake_adjust')),
  qty_delta NUMERIC(14, 4) NOT NULL CHECK (qty_delta <> 0),
  unit_cost_piasters NUMERIC(14, 4) NOT NULL DEFAULT 0,
  total_cost_piasters BIGINT NOT NULL DEFAULT 0,
  source_entity_type TEXT,
  source_entity_id UUID,
  processed_by_user_id UUID NOT NULL,
  notes TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  FOREIGN KEY (tenant_id, branch_id) REFERENCES public.branches(tenant_id, id) ON DELETE SET NULL (branch_id),
  FOREIGN KEY (tenant_id, raw_ingredient_id) REFERENCES public.raw_ingredients(tenant_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (tenant_id, processed_by_user_id) REFERENCES public.users(tenant_id, id) ON DELETE RESTRICT
);

-- ----------------------------------------------------------------------------
-- 4. Lounge POS, Order Lines & Immutable Customer Ledger
-- ----------------------------------------------------------------------------
CREATE TABLE public.lounge_invoices (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  branch_id UUID,
  table_label TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'open'
    CHECK (status IN ('open', 'closed', 'transferred', 'voided')),
  payment_status TEXT NOT NULL DEFAULT 'open'
    CHECK (payment_status IN ('open', 'cash', 'instapay', 'wallet', 'split', 'credit', 'transferred', 'voided')),
  total_piasters BIGINT NOT NULL DEFAULT 0 CHECK (total_piasters >= 0),
  paid_cash_piasters BIGINT NOT NULL DEFAULT 0 CHECK (paid_cash_piasters >= 0),
  paid_digital_piasters BIGINT NOT NULL DEFAULT 0 CHECK (paid_digital_piasters >= 0),
  customer_id UUID,
  origin_invoice_id UUID,
  origin_session_id UUID,
  processed_by_user_id UUID,
  closed_at TIMESTAMPTZ,
  notes TEXT,
  version INTEGER NOT NULL DEFAULT 1,
  legacy_id TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  CHECK (status NOT IN ('closed', 'transferred', 'voided') OR processed_by_user_id IS NOT NULL),
  UNIQUE (tenant_id, id),
  FOREIGN KEY (tenant_id, branch_id) REFERENCES public.branches(tenant_id, id) ON DELETE SET NULL (branch_id),
  FOREIGN KEY (tenant_id, customer_id) REFERENCES public.customers(tenant_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (tenant_id, origin_session_id) REFERENCES public.sessions(tenant_id, id) ON DELETE SET NULL (origin_session_id),
  FOREIGN KEY (tenant_id, processed_by_user_id) REFERENCES public.users(tenant_id, id) ON DELETE RESTRICT
);

CREATE TABLE public.session_orders (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  session_id UUID NOT NULL,
  menu_item_id UUID,
  item_name_snapshot TEXT NOT NULL,
  unit_price_piasters BIGINT NOT NULL CHECK (unit_price_piasters >= 0),
  qty INTEGER NOT NULL CHECK (qty > 0),
  total_piasters BIGINT NOT NULL CHECK (total_piasters >= 0),
  modifiers_json JSONB NOT NULL DEFAULT '[]'::jsonb,
  origin_invoice_id UUID,
  processed_by_user_id UUID,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  FOREIGN KEY (tenant_id, session_id) REFERENCES public.sessions(tenant_id, id) ON DELETE CASCADE,
  FOREIGN KEY (tenant_id, menu_item_id) REFERENCES public.menu_items(tenant_id, id) ON DELETE SET NULL (menu_item_id),
  FOREIGN KEY (tenant_id, processed_by_user_id) REFERENCES public.users(tenant_id, id) ON DELETE RESTRICT
);

CREATE TABLE public.lounge_invoice_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  lounge_invoice_id UUID NOT NULL,
  menu_item_id UUID,
  item_name_snapshot TEXT NOT NULL,
  unit_price_piasters BIGINT NOT NULL CHECK (unit_price_piasters >= 0),
  qty INTEGER NOT NULL CHECK (qty > 0),
  total_piasters BIGINT NOT NULL CHECK (total_piasters >= 0),
  modifiers_json JSONB NOT NULL DEFAULT '[]'::jsonb,
  origin_session_id UUID,
  processed_by_user_id UUID,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  FOREIGN KEY (tenant_id, lounge_invoice_id) REFERENCES public.lounge_invoices(tenant_id, id) ON DELETE CASCADE,
  FOREIGN KEY (tenant_id, menu_item_id) REFERENCES public.menu_items(tenant_id, id) ON DELETE SET NULL (menu_item_id),
  FOREIGN KEY (tenant_id, processed_by_user_id) REFERENCES public.users(tenant_id, id) ON DELETE RESTRICT
);

CREATE TABLE public.customer_ledger (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  branch_id UUID,
  customer_id UUID NOT NULL,
  entry_type TEXT NOT NULL
    CHECK (entry_type IN ('debt_session', 'debt_lounge', 'debt_order', 'payment', 'opening_balance', 'reversal')),
  amount_piasters BIGINT NOT NULL CHECK (amount_piasters <> 0),
  running_balance_piasters BIGINT NOT NULL DEFAULT 0,
  source_entity_type TEXT,
  source_entity_id UUID,
  reversal_of_id UUID,
  processed_by_user_id UUID NOT NULL,
  description TEXT NOT NULL DEFAULT '',
  posted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  legacy_id TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (tenant_id, id),
  FOREIGN KEY (tenant_id, branch_id) REFERENCES public.branches(tenant_id, id) ON DELETE SET NULL (branch_id),
  FOREIGN KEY (tenant_id, customer_id) REFERENCES public.customers(tenant_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (tenant_id, reversal_of_id) REFERENCES public.customer_ledger(tenant_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (tenant_id, processed_by_user_id) REFERENCES public.users(tenant_id, id) ON DELETE RESTRICT
);
