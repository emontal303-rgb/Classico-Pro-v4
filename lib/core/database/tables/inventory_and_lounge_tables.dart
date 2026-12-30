import 'package:classico_pro/core/database/tables/tenant_and_device_tables.dart';
import 'package:drift/drift.dart';

/// Raw ingredients matching `public.raw_ingredients`.
///
/// NOTE: `NUMERIC(14,4)` columns (`currentQty`, `minThreshold`,
/// `wacCostPiastersPerUnit`, `qtyBaseUnits`, `qtyDelta`, `unitCostPiasters`)
/// are stored as exact integer fixed-point `×10,000` (`ScaledQty`).
@DataClassName('RawIngredientRow')
@TableIndex(name: 'idx_raw_ingredients_tenant_updated', columns: {#tenantId, #updatedAt})
@TableIndex.sql('''
  CREATE INDEX idx_raw_ingredients_low_stock
    ON raw_ingredients (tenant_id, current_qty, min_threshold)
    WHERE deleted_at IS NULL AND is_active = 1;
''')
class RawIngredients extends Table {
  TextColumn get id => text()();
  TextColumn get tenantId => text().references(Tenants, #id, onDelete: KeyAction.cascade)();
  TextColumn get branchId => text().nullable().references(Branches, #id, onDelete: KeyAction.setNull)();
  TextColumn get name => text()();
  TextColumn get baseUnit => text().customConstraint(
    "NOT NULL CHECK (base_unit IN ('g', 'ml', 'pcs'))",
  )();
  IntColumn get currentQty => integer().withDefault(const Constant(0))();
  IntColumn get minThreshold => integer().withDefault(const Constant(0))();
  IntColumn get wacCostPiastersPerUnit => integer().withDefault(const Constant(0))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// Sellable menu items matching `public.menu_items`.
@DataClassName('MenuItemRow')
@TableIndex(name: 'idx_menu_items_tenant_updated', columns: {#tenantId, #updatedAt})
class MenuItems extends Table {
  TextColumn get id => text()();
  TextColumn get tenantId => text().references(Tenants, #id, onDelete: KeyAction.cascade)();
  TextColumn get name => text()();
  TextColumn get categoryKey => text().withDefault(const Constant('other'))();
  IntColumn get salePricePiasters => integer().customConstraint(
    'NOT NULL DEFAULT 0 CHECK (sale_price_piasters >= 0)',
  )();
  BoolColumn get isDirectStock => boolean().withDefault(const Constant(false))();
  TextColumn get directIngredientId =>
      text().nullable().references(RawIngredients, #id, onDelete: KeyAction.setNull)();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  TextColumn get legacyId => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// BOM recipe header matching `public.recipes`.
@DataClassName('RecipeRow')
@TableIndex(name: 'idx_recipes_tenant_updated', columns: {#tenantId, #updatedAt})
class Recipes extends Table {
  TextColumn get id => text()();
  TextColumn get tenantId => text().references(Tenants, #id, onDelete: KeyAction.cascade)();
  TextColumn get menuItemId =>
      text().unique().references(MenuItems, #id, onDelete: KeyAction.cascade)();
  IntColumn get yieldQty => integer().customConstraint(
    'NOT NULL DEFAULT 10000 CHECK (yield_qty > 0)',
  )();
  TextColumn get modifiersJson => text().withDefault(const Constant('[]'))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// BOM recipe lines matching `public.recipe_items`.
@DataClassName('RecipeItemRow')
@TableIndex.sql('''
  CREATE INDEX idx_recipe_items_recipe
    ON recipe_items (recipe_id) WHERE deleted_at IS NULL;
''')
class RecipeItems extends Table {
  TextColumn get id => text()();
  TextColumn get tenantId => text().references(Tenants, #id, onDelete: KeyAction.cascade)();
  TextColumn get recipeId => text().references(Recipes, #id, onDelete: KeyAction.cascade)();
  TextColumn get rawIngredientId =>
      text().references(RawIngredients, #id, onDelete: KeyAction.restrict)();
  IntColumn get qtyBaseUnits => integer().customConstraint(
    'NOT NULL CHECK (qty_base_units > 0)',
  )();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};

  @override
  List<Set<Column<Object>>> get uniqueKeys => <Set<Column<Object>>>[
    <Column<Object>>{recipeId, rawIngredientId},
  ];
}

/// Immutable append-only stock movement ledger matching `public.stock_movements`.
@DataClassName('StockMovementRow')
@TableIndex.sql('''
  CREATE INDEX idx_stock_movements_ing
    ON stock_movements (tenant_id, raw_ingredient_id, created_at DESC);
''')
class StockMovements extends Table {
  TextColumn get id => text()();
  TextColumn get tenantId => text().references(Tenants, #id, onDelete: KeyAction.cascade)();
  TextColumn get branchId => text().nullable().references(Branches, #id, onDelete: KeyAction.setNull)();
  TextColumn get rawIngredientId =>
      text().references(RawIngredients, #id, onDelete: KeyAction.restrict)();
  TextColumn get movementType => text().customConstraint(
    "NOT NULL CHECK (movement_type IN ('purchase', 'sale_deduction', 'void_reversal', 'waste', 'stocktake_adjust'))",
  )();
  IntColumn get qtyDelta => integer().customConstraint(
    'NOT NULL CHECK (qty_delta <> 0)',
  )();
  IntColumn get unitCostPiasters => integer().withDefault(const Constant(0))();
  IntColumn get totalCostPiasters => integer().withDefault(const Constant(0))();
  TextColumn get sourceEntityType => text().nullable()();
  TextColumn get sourceEntityId => text().nullable()();
  TextColumn get processedByUserId =>
      text().nullable().references(Users, #id, onDelete: KeyAction.restrict)();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// Lounge POS invoices matching `public.lounge_invoices`.
@DataClassName('LoungeInvoiceRow')
@TableIndex(name: 'idx_lounge_invoices_tenant_updated', columns: {#tenantId, #updatedAt})
@TableIndex.sql('''
  CREATE INDEX idx_lounge_invoices_keyset
    ON lounge_invoices (tenant_id, created_at DESC, id DESC);
''')
class LoungeInvoices extends Table {
  TextColumn get id => text()();
  TextColumn get tenantId => text().references(Tenants, #id, onDelete: KeyAction.cascade)();
  TextColumn get branchId => text().nullable().references(Branches, #id, onDelete: KeyAction.setNull)();
  TextColumn get tableLabel => text()();
  TextColumn get status => text().customConstraint(
    "NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'closed', 'transferred', 'voided'))",
  )();
  TextColumn get paymentStatus => text().customConstraint(
    "NOT NULL DEFAULT 'open' CHECK (payment_status IN ('open', 'cash', 'instapay', 'wallet', 'split', 'credit', 'transferred', 'voided'))",
  )();
  IntColumn get totalPiasters => integer().customConstraint(
    'NOT NULL DEFAULT 0 CHECK (total_piasters >= 0)',
  )();
  IntColumn get paidCashPiasters => integer().customConstraint(
    'NOT NULL DEFAULT 0 CHECK (paid_cash_piasters >= 0)',
  )();
  IntColumn get paidDigitalPiasters => integer().customConstraint(
    'NOT NULL DEFAULT 0 CHECK (paid_digital_piasters >= 0)',
  )();
  TextColumn get customerId =>
      text().nullable().references(Customers, #id, onDelete: KeyAction.restrict)();
  TextColumn get originInvoiceId => text().nullable()();
  TextColumn get originSessionId =>
      text().nullable().references(Sessions, #id, onDelete: KeyAction.setNull)();
  TextColumn get processedByUserId =>
      text().nullable().references(Users, #id, onDelete: KeyAction.restrict)();
  DateTimeColumn get closedAt => dateTime().nullable()();
  TextColumn get notes => text().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  TextColumn get legacyId => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// Session order lines matching `public.session_orders` (price-snapshotted).
@DataClassName('SessionOrderRow')
@TableIndex.sql('''
  CREATE INDEX idx_session_orders_session
    ON session_orders (session_id) WHERE deleted_at IS NULL;
''')
class SessionOrders extends Table {
  TextColumn get id => text()();
  TextColumn get tenantId => text().references(Tenants, #id, onDelete: KeyAction.cascade)();
  TextColumn get sessionId => text().references(Sessions, #id, onDelete: KeyAction.cascade)();
  TextColumn get menuItemId =>
      text().nullable().references(MenuItems, #id, onDelete: KeyAction.setNull)();
  TextColumn get itemNameSnapshot => text()();
  IntColumn get unitPricePiasters => integer().customConstraint(
    'NOT NULL CHECK (unit_price_piasters >= 0)',
  )();
  IntColumn get qty => integer().customConstraint('NOT NULL CHECK (qty > 0)')();
  IntColumn get totalPiasters => integer().customConstraint(
    'NOT NULL CHECK (total_piasters >= 0)',
  )();
  TextColumn get modifiersJson => text().withDefault(const Constant('[]'))();
  TextColumn get originInvoiceId => text().nullable()();
  TextColumn get processedByUserId =>
      text().nullable().references(Users, #id, onDelete: KeyAction.restrict)();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// Lounge invoice lines matching `public.lounge_invoice_items`.
@DataClassName('LoungeInvoiceItemRow')
@TableIndex.sql('''
  CREATE INDEX idx_lounge_items_invoice
    ON lounge_invoice_items (lounge_invoice_id) WHERE deleted_at IS NULL;
''')
class LoungeInvoiceItems extends Table {
  TextColumn get id => text()();
  TextColumn get tenantId => text().references(Tenants, #id, onDelete: KeyAction.cascade)();
  TextColumn get loungeInvoiceId =>
      text().references(LoungeInvoices, #id, onDelete: KeyAction.cascade)();
  TextColumn get menuItemId =>
      text().nullable().references(MenuItems, #id, onDelete: KeyAction.setNull)();
  TextColumn get itemNameSnapshot => text()();
  IntColumn get unitPricePiasters => integer().customConstraint(
    'NOT NULL CHECK (unit_price_piasters >= 0)',
  )();
  IntColumn get qty => integer().customConstraint('NOT NULL CHECK (qty > 0)')();
  IntColumn get totalPiasters => integer().customConstraint(
    'NOT NULL CHECK (total_piasters >= 0)',
  )();
  TextColumn get modifiersJson => text().withDefault(const Constant('[]'))();
  TextColumn get originSessionId => text().nullable()();
  TextColumn get processedByUserId =>
      text().nullable().references(Users, #id, onDelete: KeyAction.restrict)();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// Immutable append-only credit customer ledger matching `public.customer_ledger`.
@DataClassName('CustomerLedgerRow')
@TableIndex.sql('''
  CREATE INDEX idx_customer_ledger_customer
    ON customer_ledger (tenant_id, customer_id, posted_at DESC, id DESC);
''')
@TableIndex.sql('''
  CREATE UNIQUE INDEX uq_customer_ledger_reversal_once
    ON customer_ledger (tenant_id, reversal_of_id)
    WHERE reversal_of_id IS NOT NULL;
''')
class CustomerLedger extends Table {
  TextColumn get id => text()();
  TextColumn get tenantId => text().references(Tenants, #id, onDelete: KeyAction.cascade)();
  TextColumn get branchId => text().nullable().references(Branches, #id, onDelete: KeyAction.setNull)();
  TextColumn get customerId => text().references(Customers, #id, onDelete: KeyAction.restrict)();
  TextColumn get entryType => text().customConstraint(
    "NOT NULL CHECK (entry_type IN ('debt_session', 'debt_lounge', 'debt_order', 'payment', 'opening_balance', 'reversal'))",
  )();
  IntColumn get amountPiasters => integer().customConstraint(
    'NOT NULL CHECK (amount_piasters <> 0)',
  )();
  IntColumn get runningBalancePiasters => integer().withDefault(const Constant(0))();
  TextColumn get sourceEntityType => text().nullable()();
  TextColumn get sourceEntityId => text().nullable()();
  TextColumn get reversalOfId => text().nullable()();
  TextColumn get processedByUserId => text().references(Users, #id, onDelete: KeyAction.restrict)();
  TextColumn get description => text().withDefault(const Constant(''))();
  DateTimeColumn get postedAt => dateTime().withDefault(currentDateAndTime)();
  TextColumn get legacyId => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}
