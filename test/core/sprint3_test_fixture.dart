import 'package:classico_pro/core/accounting/posting_service.dart';
import 'package:classico_pro/core/accounting/reversal_service.dart';
import 'package:classico_pro/core/accounting/scaled_qty.dart';
import 'package:classico_pro/core/accounting/voucher_reversal_helper.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/drift_db_connection.dart';
import 'package:classico_pro/core/inventory/inventory_bom_service.dart';
import 'package:classico_pro/core/transfers/customer_account_service.dart';
import 'package:classico_pro/core/transfers/invoice_settlement_service.dart';
import 'package:classico_pro/core/transfers/invoice_transfer_service.dart';
import 'package:drift/drift.dart' as drift;

/// Shared deterministic database fixture for Sprint 3 transfer/credit tests.
class Sprint3Fixture {
  Sprint3Fixture._({
    required this.db,
    required this.posting,
    required this.reversal,
    required this.voucherReversal,
    required this.inventory,
    required this.transfers,
    required this.settlement,
    required this.customerAccounts,
  });

  static const String tenantId = 'tenant-1';
  static const String cashierId = 'user-cashier';
  static const String customerId = 'cust-1';
  static const String coffeeIngId = 'ing-coffee';
  static const String coffeeItemId = 'item-coffee';
  static final DateTime t0 = DateTime.utc(2026, 12, 27, 12, 0, 0);

  final AppDatabase db;
  final PostingService posting;
  final ReversalService reversal;
  final VoucherReversalHelper voucherReversal;
  final InventoryBomService inventory;
  final InvoiceTransferService transfers;
  final InvoiceSettlementService settlement;
  final CustomerAccountService customerAccounts;

  static Future<Sprint3Fixture> create() async {
    final AppDatabase db = openInMemoryTestDatabase();
    final PostingService posting = PostingService(db);
    final ReversalService reversal = ReversalService(db, posting);
    final VoucherReversalHelper voucherReversal = VoucherReversalHelper(
      db,
      reversal,
    );
    final InventoryBomService inventory = InventoryBomService(db, posting);
    final InvoiceTransferService transfers = InvoiceTransferService(
      db: db,
      posting: posting,
      inventory: inventory,
    );
    final InvoiceSettlementService settlement = InvoiceSettlementService(
      db: db,
      posting: posting,
      inventory: inventory,
    );
    final CustomerAccountService customerAccounts = CustomerAccountService(
      db: db,
      posting: posting,
      inventory: inventory,
    );

    await db.into(db.tenants).insert(
      TenantsCompanion.insert(
        id: tenantId,
        masterDeviceSerial: 'CP-WIN-XFER-0001',
      ),
    );
    await db.into(db.users).insert(
      UsersCompanion.insert(
        id: cashierId,
        tenantId: tenantId,
        username: 'cashier1',
        passwordHash: 'pbkdf2:test',
      ),
    );
    await posting.ensureDefaultAccounts(tenantId);
    await settlement.ensureDefaultPricingTypes(tenantId);

    await db.operationsDao.insertGamingDevice(
      GamingDevicesCompanion.insert(id: 'dev-1', tenantId: tenantId, name: 'PS5-1'),
    );
    await db.operationsDao.insertGamingDevice(
      GamingDevicesCompanion.insert(id: 'dev-2', tenantId: tenantId, name: 'PS5-2'),
    );
    await db.operationsDao.insertCustomer(
      CustomersCompanion.insert(
        id: customerId,
        tenantId: tenantId,
        name: 'أحمد علي',
        creditLimitPiasters: const drift.Value<int>(20000),
      ),
    );
    await db.inventoryDao.insertIngredient(
      RawIngredientsCompanion.insert(
        id: coffeeIngId,
        tenantId: tenantId,
        name: 'بن تركي',
        baseUnit: 'g',
      ),
    );
    await inventory.purchaseIngredient(
      tenantId: tenantId,
      rawIngredientId: coffeeIngId,
      inputQty: ScaledQty.fromInt(1000),
      inputUnit: 'g',
      totalCostPiasters: 50000,
      processedByUserId: cashierId,
      occurredAtUtc: t0,
    );
    await db.inventoryDao.insertMenuItem(
      MenuItemsCompanion.insert(
        id: coffeeItemId,
        tenantId: tenantId,
        name: 'قهوة تركي',
        salePricePiasters: const drift.Value<int>(2500),
      ),
    );
    await db.inventoryDao.insertRecipe(
      RecipesCompanion.insert(
        id: 'rec-coffee',
        tenantId: tenantId,
        menuItemId: coffeeItemId,
      ),
    );
    await db.inventoryDao.insertRecipeItem(
      RecipeItemsCompanion.insert(
        id: 'ri-coffee',
        tenantId: tenantId,
        recipeId: 'rec-coffee',
        rawIngredientId: coffeeIngId,
        qtyBaseUnits: 10 * ScaledQty.scale,
      ),
    );

    return Sprint3Fixture._(
      db: db,
      posting: posting,
      reversal: reversal,
      voucherReversal: voucherReversal,
      inventory: inventory,
      transfers: transfers,
      settlement: settlement,
      customerAccounts: customerAccounts,
    );
  }

  Future<void> dispose() => db.close();
}
