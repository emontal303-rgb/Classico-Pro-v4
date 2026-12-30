import 'package:classico_pro/core/accounting/ledger_account_codes.dart';
import 'package:classico_pro/core/accounting/posting_service.dart';
import 'package:classico_pro/core/accounting/reversal_service.dart';
import 'package:classico_pro/core/accounting/scaled_qty.dart';
import 'package:classico_pro/core/accounting/voucher_reversal_helper.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/drift_db_connection.dart';
import 'package:classico_pro/core/inventory/inventory_bom_service.dart';
import 'package:classico_pro/core/inventory/recipe_models.dart';
import 'package:drift/drift.dart' as drift;
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late PostingService posting;
  late ReversalService reversal;
  late VoucherReversalHelper voucherReversal;
  late InventoryBomService inventory;

  const String tenantId = 'tenant-bom';
  const String userId = 'user-admin';
  final DateTime fixedNow = DateTime.utc(2026, 12, 27, 14, 0, 0);

  setUp(() async {
    db = openInMemoryTestDatabase();
    posting = PostingService(db);
    reversal = ReversalService(db, posting);
    voucherReversal = VoucherReversalHelper(db, reversal);
    inventory = InventoryBomService(db, posting);

    await db.into(db.tenants).insert(
      TenantsCompanion.insert(
        id: tenantId,
        masterDeviceSerial: 'CP-WIN-BOM-0001',
      ),
    );
    await db.into(db.users).insert(
      UsersCompanion.insert(
        id: userId,
        tenantId: tenantId,
        username: 'admin',
        passwordHash: 'pbkdf2:test',
      ),
    );
    await posting.ensureDefaultAccounts(tenantId);
  });

  tearDown(() async {
    await db.close();
  });

  test('BOM recipe purchase, WAC, modifiers, waste, stocktake, and void reversal', () async {
    const String coffeeId = 'ing-coffee';
    const String milkId = 'ing-milk';
    const String pepsiIngId = 'ing-pepsi';
    const String latteId = 'item-latte';
    const String pepsiId = 'item-pepsi';

    await db.inventoryDao.insertIngredient(
      RawIngredientsCompanion.insert(
        id: coffeeId,
        tenantId: tenantId,
        name: 'بن',
        baseUnit: 'g',
        minThreshold: const drift.Value<int>(500 * ScaledQty.scale),
      ),
    );
    await db.inventoryDao.insertIngredient(
      RawIngredientsCompanion.insert(
        id: milkId,
        tenantId: tenantId,
        name: 'لبن',
        baseUnit: 'ml',
      ),
    );
    await db.inventoryDao.insertIngredient(
      RawIngredientsCompanion.insert(
        id: pepsiIngId,
        tenantId: tenantId,
        name: 'بيبسي كانز',
        baseUnit: 'pcs',
      ),
    );

    final StockPurchaseResult p1 = await inventory.purchaseIngredient(
      tenantId: tenantId,
      rawIngredientId: coffeeId,
      inputQty: ScaledQty.fromInt(5),
      inputUnit: 'kg',
      totalCostPiasters: 180000,
      processedByUserId: userId,
      occurredAtUtc: fixedNow,
    );
    expect(p1.newWacScaled, 360000);

    final StockPurchaseResult p2 = await inventory.purchaseIngredient(
      tenantId: tenantId,
      rawIngredientId: coffeeId,
      inputQty: ScaledQty.fromInt(5),
      inputUnit: 'kg',
      totalCostPiasters: 220000,
      processedByUserId: userId,
      occurredAtUtc: fixedNow,
    );
    expect(p2.newWacScaled, 400000);
    expect(p2.newCurrentQtyScaled, 10000 * ScaledQty.scale);

    await inventory.purchaseIngredient(
      tenantId: tenantId,
      rawIngredientId: milkId,
      inputQty: ScaledQty.fromInt(2),
      inputUnit: 'l',
      totalCostPiasters: 8000,
      processedByUserId: userId,
      occurredAtUtc: fixedNow,
    );

    await db.inventoryDao.insertMenuItem(
      MenuItemsCompanion.insert(
        id: latteId,
        tenantId: tenantId,
        name: 'لاتيه',
        salePricePiasters: const drift.Value<int>(4500),
      ),
    );
    await db.inventoryDao.insertRecipe(
      RecipesCompanion.insert(
        id: 'rec-latte',
        tenantId: tenantId,
        menuItemId: latteId,
      ),
    );
    await db.inventoryDao.insertRecipeItem(
      RecipeItemsCompanion.insert(
        id: 'ri-1',
        tenantId: tenantId,
        recipeId: 'rec-latte',
        rawIngredientId: coffeeId,
        qtyBaseUnits: 10 * ScaledQty.scale,
      ),
    );
    await db.inventoryDao.insertRecipeItem(
      RecipeItemsCompanion.insert(
        id: 'ri-2',
        tenantId: tenantId,
        recipeId: 'rec-latte',
        rawIngredientId: milkId,
        qtyBaseUnits: 150 * ScaledQty.scale,
      ),
    );
    await db.inventoryDao.insertMenuItem(
      MenuItemsCompanion.insert(
        id: pepsiId,
        tenantId: tenantId,
        name: 'بيبسي',
        salePricePiasters: const drift.Value<int>(2000),
        isDirectStock: const drift.Value<bool>(true),
        directIngredientId: const drift.Value<String?>(pepsiIngId),
      ),
    );

    expect(await inventory.calculateMenuItemCostPiasters(tenantId, latteId), 1000);

    final StockDeductionResult ded = await inventory.deductOrderLines(
      tenantId: tenantId,
      lines: const <OrderDeductionLine>[
        OrderDeductionLine(
          menuItemId: latteId,
          qty: 1,
          modifiers: <RecipeModifier>[
            RecipeModifier(
              id: 'double',
              name: 'دبل',
              multiplierScaled: 2 * ScaledQty.scale,
            ),
            RecipeModifier(
              id: 'no_milk',
              name: 'بدون لبن',
              rawIngredientId: milkId,
              excludeIngredient: true,
            ),
          ],
        ),
        OrderDeductionLine(menuItemId: pepsiId, qty: 1),
      ],
      sourceEntityType: 'lounge_invoice',
      sourceEntityId: 'inv-1',
      processedByUserId: userId,
      occurredAtUtc: fixedNow,
    );
    expect(ded.totalCogsPiasters, 800);
    expect(ded.wentNegativeIngredientIds, contains(pepsiIngId));
    expect(
      (await db.inventoryDao.getIngredient(tenantId, coffeeId))!.currentQty,
      9980 * ScaledQty.scale,
    );

    await reversal.reverseSourceStockMovements(
      tenantId: tenantId,
      sourceEntityType: 'lounge_invoice',
      sourceEntityId: 'inv-1',
      processedByUserId: userId,
      reason: 'إلغاء فاتورة',
      nowUtc: fixedNow,
    );
    expect(
      (await db.inventoryDao.getIngredient(tenantId, coffeeId))!.currentQty,
      10000 * ScaledQty.scale,
    );
    expect(
      (await db.inventoryDao.getIngredient(tenantId, pepsiIngId))!.currentQty,
      0,
    );

    await inventory.adjustStocktake(
      tenantId: tenantId,
      rawIngredientId: coffeeId,
      countedBaseQty: ScaledQty.fromInt(400),
      processedByUserId: userId,
      occurredAtUtc: fixedNow,
    );
    final List<RawIngredientRow> low = await inventory.listLowStockAlerts(
      tenantId,
    );
    expect(low.map((RawIngredientRow r) => r.id), contains(coffeeId));

    final String expJId = await posting.postEntry(
      tenantId: tenantId,
      entryKind: 'expense',
      processedByUserId: userId,
      postedAtUtc: fixedNow,
      lines: const <JournalLineDraft>[
        JournalLineDraft(
          accountCode: LedgerAccountCodes.operatingExpenses,
          amountPiasters: 3000,
        ),
        JournalLineDraft(
          accountCode: LedgerAccountCodes.cashDrawer,
          amountPiasters: -3000,
        ),
      ],
    );
    await db.accountingDao.insertExpense(
      ExpensesCompanion.insert(
        id: 'exp-1',
        tenantId: tenantId,
        category: 'electricity',
        amountPiasters: 3000,
        processedByUserId: userId,
        occurredAt: drift.Value<DateTime>(fixedNow),
      ),
    );
    await voucherReversal.voidExpense(
      tenantId: tenantId,
      expenseId: 'exp-1',
      journalEntryId: expJId,
      processedByUserId: userId,
      reason: 'تكرار قيد كهرباء',
      nowUtc: fixedNow,
    );
    expect((await db.accountingDao.getExpense(tenantId, 'exp-1'))!.isVoided, isTrue);
    expect(
      await db.accountingDao.sumAccountPiasters(
        tenantId: tenantId,
        accountCode: LedgerAccountCodes.operatingExpenses,
      ),
      0,
    );
  });
}
