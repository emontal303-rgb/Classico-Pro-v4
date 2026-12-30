-- ============================================================================
-- Classico Pro v4 — Migration 0002: Accounting, HR, Tournaments, Licensing,
-- Idempotency & Performance Indexes (Hardened)
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 5. Double-Entry Accounting & Pre-Aggregated Daily Summaries
-- ----------------------------------------------------------------------------
CREATE TABLE public.ledger_accounts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  code TEXT NOT NULL,
  name TEXT NOT NULL,
  account_type TEXT NOT NULL
    CHECK (account_type IN ('asset', 'liability', 'equity', 'revenue', 'expense')),
  is_system BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  UNIQUE (tenant_id, id),
  UNIQUE (tenant_id, code)
);

CREATE TABLE public.journal_entries (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  branch_id UUID,
  entry_kind TEXT NOT NULL
    CHECK (entry_kind IN (
      'session_sale', 'lounge_sale', 'credit_sale', 'customer_payment',
      'expense', 'ingredient_purchase', 'waste', 'stocktake_adjust',
      'salary_withdrawal', 'salary_settlement', 'tournament_fee',
      'tournament_prize', 'shift_variance', 'opening_balance', 'reversal'
    )),
  source_entity_type TEXT,
  source_entity_id UUID,
  reversal_of_id UUID,
  processed_by_user_id UUID NOT NULL,
  memo TEXT NOT NULL DEFAULT '',
  posted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (tenant_id, id),
  FOREIGN KEY (tenant_id, branch_id) REFERENCES public.branches(tenant_id, id) ON DELETE SET NULL (branch_id),
  FOREIGN KEY (tenant_id, reversal_of_id) REFERENCES public.journal_entries(tenant_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (tenant_id, processed_by_user_id) REFERENCES public.users(tenant_id, id) ON DELETE RESTRICT
);

CREATE TABLE public.journal_lines (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  journal_entry_id UUID NOT NULL,
  account_id UUID NOT NULL,
  amount_piasters BIGINT NOT NULL CHECK (amount_piasters <> 0),
  line_memo TEXT NOT NULL DEFAULT '',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  FOREIGN KEY (tenant_id, journal_entry_id) REFERENCES public.journal_entries(tenant_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (tenant_id, account_id) REFERENCES public.ledger_accounts(tenant_id, id) ON DELETE RESTRICT
);

CREATE TABLE public.daily_financial_summaries (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  branch_id UUID,
  summary_date DATE NOT NULL,
  ps_revenue_piasters BIGINT NOT NULL DEFAULT 0,
  lounge_revenue_piasters BIGINT NOT NULL DEFAULT 0,
  tournament_revenue_piasters BIGINT NOT NULL DEFAULT 0,
  credit_collected_piasters BIGINT NOT NULL DEFAULT 0,
  cogs_piasters BIGINT NOT NULL DEFAULT 0,
  expenses_piasters BIGINT NOT NULL DEFAULT 0,
  salaries_piasters BIGINT NOT NULL DEFAULT 0,
  waste_piasters BIGINT NOT NULL DEFAULT 0,
  net_profit_piasters BIGINT NOT NULL DEFAULT 0,
  sessions_count INTEGER NOT NULL DEFAULT 0,
  lounge_count INTEGER NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE NULLS NOT DISTINCT (tenant_id, branch_id, summary_date),
  FOREIGN KEY (tenant_id, branch_id) REFERENCES public.branches(tenant_id, id) ON DELETE SET NULL (branch_id)
);

-- ----------------------------------------------------------------------------
-- 6. Expenses & HR Salaries
-- ----------------------------------------------------------------------------
CREATE TABLE public.expenses (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  branch_id UUID,
  category TEXT NOT NULL CHECK (category IN (
    'goods', 'electricity', 'gas', 'water', 'rent',
    'spare_parts', 'maintenance', 'petty', 'other'
  )),
  amount_piasters BIGINT NOT NULL CHECK (amount_piasters > 0),
  raw_ingredient_id UUID,
  purchase_qty_base NUMERIC(14, 4),
  processed_by_user_id UUID NOT NULL,
  notes TEXT NOT NULL DEFAULT '',
  is_voided BOOLEAN NOT NULL DEFAULT FALSE,
  reversal_entry_id UUID,
  occurred_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  legacy_id TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  FOREIGN KEY (tenant_id, branch_id) REFERENCES public.branches(tenant_id, id) ON DELETE SET NULL (branch_id),
  FOREIGN KEY (tenant_id, raw_ingredient_id) REFERENCES public.raw_ingredients(tenant_id, id) ON DELETE SET NULL (raw_ingredient_id),
  FOREIGN KEY (tenant_id, processed_by_user_id) REFERENCES public.users(tenant_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (tenant_id, reversal_entry_id) REFERENCES public.journal_entries(tenant_id, id) ON DELETE SET NULL (reversal_entry_id)
);

CREATE TABLE public.salary_records (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  branch_id UUID,
  employee_user_id UUID NOT NULL,
  processed_by_user_id UUID NOT NULL,
  record_type TEXT NOT NULL CHECK (record_type IN ('withdrawal', 'settlement', 'bonus')),
  amount_piasters BIGINT NOT NULL CHECK (amount_piasters > 0),
  is_settled BOOLEAN NOT NULL DEFAULT FALSE,
  is_voided BOOLEAN NOT NULL DEFAULT FALSE,
  notes TEXT NOT NULL DEFAULT '',
  occurred_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  legacy_id TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  FOREIGN KEY (tenant_id, branch_id) REFERENCES public.branches(tenant_id, id) ON DELETE SET NULL (branch_id),
  FOREIGN KEY (tenant_id, employee_user_id) REFERENCES public.users(tenant_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (tenant_id, processed_by_user_id) REFERENCES public.users(tenant_id, id) ON DELETE RESTRICT
);

-- ----------------------------------------------------------------------------
-- 7. Tournaments (Safe Public Slug — Zero tenant_id/machine_id Exposure!)
-- ----------------------------------------------------------------------------
CREATE TABLE public.tournaments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  branch_id UUID,
  public_slug TEXT NOT NULL UNIQUE
    CHECK (public_slug ~ '^[a-z0-9][a-z0-9-]{7,48}$'),
  title TEXT NOT NULL,
  mode TEXT NOT NULL CHECK (mode IN ('cup', 'league', 'groups_knockout')),
  status TEXT NOT NULL DEFAULT 'registration'
    CHECK (status IN ('registration', 'running', 'knockout', 'completed', 'archived')),
  entry_fee_piasters BIGINT NOT NULL DEFAULT 0 CHECK (entry_fee_piasters >= 0),
  max_players INTEGER NOT NULL CHECK (max_players >= 2 AND max_players <= 64),
  groups_count INTEGER CHECK (groups_count IS NULL OR groups_count IN (2, 4, 8)),
  players_per_group INTEGER CHECK (players_per_group IS NULL OR (players_per_group >= 3 AND players_per_group <= 6)),
  qualifiers_count INTEGER CHECK (qualifiers_count IS NULL OR qualifiers_count IN (2, 4, 8, 16, 32)),
  prizes_json JSONB NOT NULL DEFAULT '[]'::jsonb,
  payment_methods_json JSONB NOT NULL DEFAULT '{}'::jsonb,
  is_registration_open BOOLEAN NOT NULL DEFAULT TRUE,
  is_archived BOOLEAN NOT NULL DEFAULT FALSE,
  completed_at TIMESTAMPTZ,
  legacy_id TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  UNIQUE (tenant_id, id),
  FOREIGN KEY (tenant_id, branch_id) REFERENCES public.branches(tenant_id, id) ON DELETE SET NULL (branch_id)
);

CREATE TABLE public.tournament_players (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  tournament_id UUID NOT NULL,
  full_name TEXT NOT NULL,
  nickname TEXT NOT NULL,
  phone TEXT,
  logo_id INTEGER NOT NULL DEFAULT 0 CHECK (logo_id >= 0 AND logo_id <= 63),
  approval_status TEXT NOT NULL DEFAULT 'pending'
    CHECK (approval_status IN ('pending', 'approved', 'rejected')),
  payment_status TEXT NOT NULL DEFAULT 'pending'
    CHECK (payment_status IN ('free', 'pending', 'partial', 'full')),
  paid_piasters BIGINT NOT NULL DEFAULT 0 CHECK (paid_piasters >= 0),
  sender_number TEXT,
  transaction_ref TEXT,
  player_token_hash TEXT,
  group_index INTEGER,
  seed_order INTEGER,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  UNIQUE (tenant_id, id),
  FOREIGN KEY (tenant_id, tournament_id) REFERENCES public.tournaments(tenant_id, id) ON DELETE CASCADE
);

CREATE UNIQUE INDEX uq_tournament_active_nickname
  ON public.tournament_players (tournament_id, LOWER(TRIM(nickname)))
  WHERE deleted_at IS NULL AND approval_status <> 'rejected';

CREATE TABLE public.tournament_matches (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  tournament_id UUID NOT NULL,
  stage TEXT NOT NULL CHECK (stage IN ('group', 'knockout', 'league')),
  group_index INTEGER,
  round_number INTEGER NOT NULL DEFAULT 1,
  match_order INTEGER NOT NULL DEFAULT 1,
  player_a_id UUID,
  player_b_id UUID,
  score_a INTEGER,
  score_b INTEGER,
  penalties_a INTEGER,
  penalties_b INTEGER,
  winner_id UUID,
  is_bye BOOLEAN NOT NULL DEFAULT FALSE,
  is_completed BOOLEAN NOT NULL DEFAULT FALSE,
  referee_name TEXT NOT NULL DEFAULT '',
  next_match_id UUID,
  next_match_slot TEXT CHECK (next_match_slot IS NULL OR next_match_slot IN ('a', 'b')),
  played_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at TIMESTAMPTZ,
  UNIQUE (tenant_id, id),
  FOREIGN KEY (tenant_id, tournament_id) REFERENCES public.tournaments(tenant_id, id) ON DELETE CASCADE,
  FOREIGN KEY (tenant_id, player_a_id) REFERENCES public.tournament_players(tenant_id, id) ON DELETE SET NULL (player_a_id),
  FOREIGN KEY (tenant_id, player_b_id) REFERENCES public.tournament_players(tenant_id, id) ON DELETE SET NULL (player_b_id),
  FOREIGN KEY (tenant_id, winner_id) REFERENCES public.tournament_players(tenant_id, id) ON DELETE SET NULL (winner_id),
  FOREIGN KEY (tenant_id, next_match_id) REFERENCES public.tournament_matches(tenant_id, id) ON DELETE SET NULL (next_match_id)
);

CREATE TABLE public.tournament_payments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  tournament_id UUID NOT NULL,
  player_id UUID NOT NULL,
  amount_piasters BIGINT NOT NULL CHECK (amount_piasters <> 0),
  method TEXT NOT NULL DEFAULT 'cash'
    CHECK (method IN ('cash', 'instapay', 'wallet', 'refund')),
  is_archived_sweep BOOLEAN NOT NULL DEFAULT FALSE,
  processed_by_user_id UUID NOT NULL,
  notes TEXT NOT NULL DEFAULT '',
  occurred_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  FOREIGN KEY (tenant_id, tournament_id) REFERENCES public.tournaments(tenant_id, id) ON DELETE CASCADE,
  FOREIGN KEY (tenant_id, player_id) REFERENCES public.tournament_players(tenant_id, id) ON DELETE RESTRICT,
  FOREIGN KEY (tenant_id, processed_by_user_id) REFERENCES public.users(tenant_id, id) ON DELETE RESTRICT
);

-- ----------------------------------------------------------------------------
-- 8. Licensing, Multi-Device Grants, Link Requests, Idempotency & Audit Log
-- ----------------------------------------------------------------------------
CREATE TABLE public.license_controls (
  device_serial TEXT PRIMARY KEY
    CHECK (device_serial = UPPER(TRIM(device_serial))),
  tenant_id UUID REFERENCES public.tenants(id) ON DELETE SET NULL,
  business_name TEXT NOT NULL DEFAULT '',
  status TEXT NOT NULL DEFAULT 'active'
    CHECK (status IN ('active', 'suspended', 'revoked')),
  base_expires_at TIMESTAMPTZ,
  override_expires_at TIMESTAMPTZ,
  adjust_days INTEGER NOT NULL DEFAULT 0,
  max_devices INTEGER NOT NULL DEFAULT 10 CHECK (max_devices >= 1 AND max_devices <= 50),
  reason TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE public.linked_device_grants (
  employee_serial TEXT PRIMARY KEY
    CHECK (employee_serial = UPPER(TRIM(employee_serial))),
  master_serial TEXT NOT NULL
    CHECK (master_serial = UPPER(TRIM(master_serial))),
  tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  branch_id UUID,
  bound_public_key TEXT
    CHECK (bound_public_key IS NULL OR bound_public_key ~ '^[0-9a-f]{64}$'),
  employee_name TEXT NOT NULL DEFAULT '',
  platform TEXT NOT NULL DEFAULT 'android'
    CHECK (platform IN ('windows', 'android', 'macos', 'linux')),
  role TEXT NOT NULL DEFAULT 'cashier'
    CHECK (role IN ('admin', 'manager', 'cashier', 'waiter', 'viewer')),
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  permissions_json JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  FOREIGN KEY (tenant_id, branch_id) REFERENCES public.branches(tenant_id, id) ON DELETE SET NULL (branch_id)
);

CREATE TABLE public.device_link_requests (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  branch_id UUID,
  master_serial TEXT NOT NULL
    CHECK (master_serial = UPPER(TRIM(master_serial))),
  business_name TEXT NOT NULL DEFAULT '',
  target_serial TEXT NOT NULL
    CHECK (target_serial = UPPER(TRIM(target_serial))),
  target_public_key TEXT
    CHECK (target_public_key IS NULL OR target_public_key ~ '^[0-9a-f]{64}$'),
  employee_name TEXT NOT NULL DEFAULT '',
  platform TEXT NOT NULL DEFAULT 'android'
    CHECK (platform IN ('windows', 'android', 'macos', 'linux')),
  role TEXT NOT NULL DEFAULT 'cashier'
    CHECK (role IN ('admin', 'manager', 'cashier', 'waiter', 'viewer')),
  permissions_json JSONB NOT NULL DEFAULT '{}'::jsonb,
  status TEXT NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'approved', 'rejected', 'cancelled')),
  expires_at TIMESTAMPTZ NOT NULL DEFAULT (NOW() + INTERVAL '24 hours'),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CHECK (master_serial <> target_serial),
  FOREIGN KEY (tenant_id, branch_id) REFERENCES public.branches(tenant_id, id) ON DELETE SET NULL (branch_id)
);

CREATE TABLE public.processed_mutations (
  tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  mutation_id UUID NOT NULL,
  entity_type TEXT NOT NULL,
  result_json JSONB NOT NULL DEFAULT '{}'::jsonb,
  processed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (tenant_id, mutation_id)
);

CREATE TABLE public.audit_logs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  tenant_id UUID NOT NULL REFERENCES public.tenants(id) ON DELETE CASCADE,
  branch_id UUID,
  device_id UUID,
  actor_user_id UUID,
  action TEXT NOT NULL,
  severity TEXT NOT NULL DEFAULT 'info'
    CHECK (severity IN ('info', 'warning', 'critical')),
  entity_type TEXT NOT NULL,
  entity_id TEXT,
  summary TEXT NOT NULL DEFAULT '',
  before_json JSONB,
  after_json JSONB,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  FOREIGN KEY (tenant_id, branch_id) REFERENCES public.branches(tenant_id, id) ON DELETE SET NULL (branch_id),
  FOREIGN KEY (tenant_id, device_id) REFERENCES public.tenant_devices(tenant_id, id) ON DELETE SET NULL (device_id),
  FOREIGN KEY (tenant_id, actor_user_id) REFERENCES public.users(tenant_id, id) ON DELETE SET NULL (actor_user_id)
);

-- ----------------------------------------------------------------------------
-- 9. Composite, Partial & Integrity Indexes
-- ----------------------------------------------------------------------------
CREATE INDEX idx_branches_tenant_updated ON public.branches (tenant_id, updated_at);
CREATE INDEX idx_tenant_devices_tenant_updated ON public.tenant_devices (tenant_id, updated_at);
CREATE INDEX idx_tenant_devices_serial ON public.tenant_devices (device_serial);
CREATE INDEX idx_users_tenant_updated ON public.users (tenant_id, updated_at);
CREATE INDEX idx_pricing_types_tenant_updated ON public.device_pricing_types (tenant_id, updated_at);
CREATE INDEX idx_gaming_devices_tenant_updated ON public.gaming_devices (tenant_id, updated_at);
CREATE INDEX idx_sessions_tenant_updated ON public.sessions (tenant_id, updated_at);
CREATE INDEX idx_sessions_keyset ON public.sessions (tenant_id, created_at DESC, id DESC);
CREATE INDEX idx_sessions_active ON public.sessions (tenant_id, status) WHERE status = 'running';
CREATE UNIQUE INDEX uq_sessions_one_running_per_device
  ON public.sessions (tenant_id, gaming_device_id)
  WHERE status = 'running' AND deleted_at IS NULL;
CREATE INDEX idx_session_orders_session ON public.session_orders (session_id) WHERE deleted_at IS NULL;
CREATE INDEX idx_raw_ingredients_tenant_updated ON public.raw_ingredients (tenant_id, updated_at);
CREATE INDEX idx_raw_ingredients_low_stock
  ON public.raw_ingredients (tenant_id, current_qty, min_threshold)
  WHERE deleted_at IS NULL AND is_active = TRUE;
CREATE INDEX idx_menu_items_tenant_updated ON public.menu_items (tenant_id, updated_at);
CREATE INDEX idx_recipes_tenant_updated ON public.recipes (tenant_id, updated_at);
CREATE INDEX idx_recipe_items_recipe ON public.recipe_items (recipe_id) WHERE deleted_at IS NULL;
CREATE INDEX idx_stock_movements_ing ON public.stock_movements (tenant_id, raw_ingredient_id, created_at DESC);
CREATE INDEX idx_lounge_invoices_tenant_updated ON public.lounge_invoices (tenant_id, updated_at);
CREATE INDEX idx_lounge_invoices_keyset ON public.lounge_invoices (tenant_id, created_at DESC, id DESC);
CREATE INDEX idx_lounge_items_invoice ON public.lounge_invoice_items (lounge_invoice_id) WHERE deleted_at IS NULL;
CREATE INDEX idx_customers_tenant_updated ON public.customers (tenant_id, updated_at);
CREATE INDEX idx_customer_ledger_customer ON public.customer_ledger (tenant_id, customer_id, posted_at DESC, id DESC);
CREATE UNIQUE INDEX uq_customer_ledger_reversal_once
  ON public.customer_ledger (tenant_id, reversal_of_id) WHERE reversal_of_id IS NOT NULL;
CREATE INDEX idx_journal_entries_keyset ON public.journal_entries (tenant_id, posted_at DESC, id DESC);
CREATE UNIQUE INDEX uq_journal_reversal_once
  ON public.journal_entries (tenant_id, reversal_of_id) WHERE reversal_of_id IS NOT NULL;
CREATE INDEX idx_journal_lines_entry ON public.journal_lines (journal_entry_id);
CREATE INDEX idx_journal_lines_account ON public.journal_lines (tenant_id, account_id);
CREATE INDEX idx_daily_summaries_lookup ON public.daily_financial_summaries (tenant_id, summary_date DESC);
CREATE INDEX idx_expenses_tenant_updated ON public.expenses (tenant_id, updated_at);
CREATE INDEX idx_expenses_keyset ON public.expenses (tenant_id, occurred_at DESC, id DESC);
CREATE INDEX idx_expenses_ingredient ON public.expenses (raw_ingredient_id) WHERE raw_ingredient_id IS NOT NULL;
CREATE INDEX idx_salary_records_emp ON public.salary_records (tenant_id, employee_user_id, occurred_at DESC);
CREATE INDEX idx_salary_records_tenant_updated ON public.salary_records (tenant_id, updated_at);
CREATE INDEX idx_tournaments_tenant_updated ON public.tournaments (tenant_id, updated_at);
CREATE INDEX idx_tournament_players_tourn ON public.tournament_players (tournament_id) WHERE deleted_at IS NULL;
CREATE INDEX idx_tournament_matches_tourn ON public.tournament_matches (tournament_id) WHERE deleted_at IS NULL;
CREATE INDEX idx_tournament_matches_next ON public.tournament_matches (next_match_id) WHERE next_match_id IS NOT NULL;
CREATE INDEX idx_tournament_payments_tourn ON public.tournament_payments (tournament_id, occurred_at DESC);
CREATE INDEX idx_linked_grants_tenant ON public.linked_device_grants (tenant_id, is_active);
CREATE INDEX idx_link_requests_target ON public.device_link_requests (target_serial, status) WHERE status = 'pending';
CREATE INDEX idx_link_requests_tenant ON public.device_link_requests (tenant_id, status);
CREATE INDEX idx_audit_logs_keyset ON public.audit_logs (tenant_id, created_at DESC, id DESC);
