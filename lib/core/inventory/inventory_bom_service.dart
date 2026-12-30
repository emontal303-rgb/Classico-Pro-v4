import 'package:classico_pro/core/accounting/accounting_exception.dart';
import 'package:classico_pro/core/accounting/ledger_account_codes.dart';
import 'package:classico_pro/core/accounting/posting_service.dart';
import 'package:classico_pro/core/accounting/scaled_qty.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/inventory/bom_deduction_engine.dart';
import 'package:classico_pro/core/inventory/inventory_adjustment_ops.dart';
import 'package:classico_pro/core/inventory/recipe_models.dart';
import 'package:drift/drift.dart';

/// Gram/ml/pcs Recipe & BOM inventory engine with exact fixed-point math,
/// unit conversion, Weighted Average Cost (WAC), modifiers, low-stock alerts,
/// tenant scoping, and immutable `stock_movements`.
class InventoryBomService {
  InventoryBomService(this.db, this.posting)
    : _adjustments = InventoryAdjustmentOps(db, posting);

  final AppDatabase db;
  final PostingService posting;
  final InventoryAdjustmentOps _adjustments;

  Future<StockPurchaseResult> purchaseIngredient({
    required String tenantId,
    String? branchId,
    required String rawIngredientId,
    required ScaledQty inputQty,
    required String inputUnit,
    required int totalCostPiasters,
    required String processedByUserId,
    String paymentMethod = 'cash',
    bool postJournalEntry = true,
    String? sourceEntityType,
    String? sourceEntityId,
    int? packSize,
    String notes = '',
    DateTime? occurredAtUtc,
  }) async {
    if (processedByUserId.trim().isEmpty) {
      throw const AccountingException(
        'MISSING_ACTOR',
        'يجب تحديد الموظف المسؤول عن الشراء.',
      );
    }
    if (totalCostPiasters < 0) {
      throw const AccountingException(
        'INVALID_PURCHASE_COST',
        'تكلفة الشراء لا يمكن أن تكون سالبة.',
      );
    }
    final DateTime whenUtc = (occurredAtUtc ?? DateTime.now()).toUtc();
    late StockPurchaseResult result;

    await db.transaction(() async {
      final RawIngredientRow? ing = await db.inventoryDao.getIngredient(
        tenantId,
        rawIngredientId,
      );
      if (ing == null || ing.deletedAt != null) {
        throw const AccountingException('INGREDIENT_NOT_FOUND', 'الخامة غير موجودة.');
      }

      final int addedBaseScaled = UnitConverter.toBaseQtyScaled(
        inputQty: inputQty,
        inputUnit: inputUnit,
        baseUnit: ing.baseUnit,
        packSize: packSize,
      );
      final int newWacScaled = ScaledQty.computeWeightedAverageCostScaled(
        currentQtyScaled: ing.currentQty,
        currentWacScaled: ing.wacCostPiastersPerUnit,
        purchaseQtyScaled: addedBaseScaled,
        purchaseTotalCostPiasters: totalCostPiasters,
      );
      final int unitCostScaled = ScaledQty.computeWeightedAverageCostScaled(
        currentQtyScaled: 0,
        currentWacScaled: 0,
        purchaseQtyScaled: addedBaseScaled,
        purchaseTotalCostPiasters: totalCostPiasters,
      );
      final int nextQty = ing.currentQty + addedBaseScaled;
      final String movementId = posting.newId();
      final String effectiveSourceType = sourceEntityType ?? 'stock_movement';
      final String effectiveSourceId = sourceEntityId ?? movementId;

      await db.inventoryDao.insertStockMovement(
        StockMovementsCompanion.insert(
          id: movementId,
          tenantId: tenantId,
          branchId: Value<String?>(branchId),
          rawIngredientId: rawIngredientId,
          movementType: 'purchase',
          qtyDelta: addedBaseScaled,
          unitCostPiasters: Value<int>(unitCostScaled),
          totalCostPiasters: Value<int>(totalCostPiasters),
          sourceEntityType: Value<String?>(effectiveSourceType),
          sourceEntityId: Value<String?>(effectiveSourceId),
          processedByUserId: Value<String?>(processedByUserId),
          notes: Value<String>(notes),
          createdAt: Value<DateTime>(whenUtc),
          updatedAt: Value<DateTime>(whenUtc),
        ),
      );
      await db.inventoryDao.updateIngredientStockAndWac(
        tenantId: tenantId,
        id: rawIngredientId,
        currentQtyScaled: nextQty,
        wacCostScaled: newWacScaled,
      );

      if (postJournalEntry && totalCostPiasters > 0) {
        final String creditAccount = paymentMethod == 'supplier_credit'
            ? LedgerAccountCodes.supplierPayables
            : LedgerAccountCodes.assetAccountForPaymentMethod(paymentMethod);
        await posting.postEntry(
          tenantId: tenantId,
          branchId: branchId,
          entryKind: 'ingredient_purchase',
          sourceEntityType: effectiveSourceType,
          sourceEntityId: effectiveSourceId,
          processedByUserId: processedByUserId,
          memo: notes.isEmpty ? 'شراء خامة: ${ing.name}' : notes,
          postedAtUtc: whenUtc,
          lines: <JournalLineDraft>[
            JournalLineDraft(
              accountCode: LedgerAccountCodes.rawInventory,
              amountPiasters: totalCostPiasters,
            ),
            JournalLineDraft(
              accountCode: creditAccount,
              amountPiasters: -totalCostPiasters,
            ),
          ],
        );
      }

      await posting.writeAuditLog(
        tenantId: tenantId,
        branchId: branchId,
        actorUserId: processedByUserId,
        action: 'ingredient_purchased',
        entityType: 'raw_ingredient',
        entityId: rawIngredientId,
        summary: 'شراء ${ing.name} (+${ScaledQty.fromScaled(addedBaseScaled).toDecimal4()} ${ing.baseUnit})',
        createdAtUtc: whenUtc,
      );

      result = StockPurchaseResult(
        movementId: movementId,
        addedBaseQtyScaled: addedBaseScaled,
        previousWacScaled: ing.wacCostPiastersPerUnit,
        newWacScaled: newWacScaled,
        newCurrentQtyScaled: nextQty,
        totalCostPiasters: totalCostPiasters,
      );
    });

    return result;
  }

  Future<StockDeductionResult> deductOrderLines({
    required String tenantId,
    String? branchId,
    required List<OrderDeductionLine> lines,
    required String sourceEntityType,
    required String sourceEntityId,
    required String processedByUserId,
    DateTime? occurredAtUtc,
  }) => executeOrderBomDeductions(
    db: db,
    posting: posting,
    tenantId: tenantId,
    branchId: branchId,
    lines: lines,
    sourceEntityType: sourceEntityType,
    sourceEntityId: sourceEntityId,
    processedByUserId: processedByUserId,
    occurredAtUtc: occurredAtUtc,
  );

  Future<({String movementId, int wasteCostPiasters})> recordWaste({
    required String tenantId,
    String? branchId,
    required String rawIngredientId,
    required ScaledQty inputQty,
    required String inputUnit,
    required String processedByUserId,
    String notes = '',
    DateTime? occurredAtUtc,
  }) => _adjustments.recordWaste(
    tenantId: tenantId,
    branchId: branchId,
    rawIngredientId: rawIngredientId,
    inputQty: inputQty,
    inputUnit: inputUnit,
    processedByUserId: processedByUserId,
    notes: notes,
    occurredAtUtc: occurredAtUtc,
  );

  Future<StocktakeResult> adjustStocktake({
    required String tenantId,
    String? branchId,
    required String rawIngredientId,
    required ScaledQty countedBaseQty,
    required String processedByUserId,
    String notes = '',
    DateTime? occurredAtUtc,
  }) => _adjustments.adjustStocktake(
    tenantId: tenantId,
    branchId: branchId,
    rawIngredientId: rawIngredientId,
    countedBaseQty: countedBaseQty,
    processedByUserId: processedByUserId,
    notes: notes,
    occurredAtUtc: occurredAtUtc,
  );

  /// Calculates estimated unit cost in piasters for one unit of [menuItemId].
  Future<int> calculateMenuItemCostPiasters(
    String tenantId,
    String menuItemId,
  ) async {
    final MenuItemRow? item = await db.inventoryDao.getMenuItem(
      tenantId,
      menuItemId,
    );
    if (item == null || item.deletedAt != null) return 0;

    if (item.isDirectStock && item.directIngredientId != null) {
      final RawIngredientRow? ing = await db.inventoryDao.getIngredient(
        tenantId,
        item.directIngredientId!,
      );
      if (ing == null || ing.deletedAt != null) return 0;
      return ScaledQty.computeTotalCostPiasters(
        qtyScaled: ScaledQty.scale,
        unitCostPiastersScaled: ing.wacCostPiastersPerUnit,
      );
    }

    final RecipeRow? recipe = await db.inventoryDao.getRecipeForMenuItem(
      tenantId,
      menuItemId,
    );
    if (recipe == null) return 0;
    final List<RecipeItemRow> rItems = await db.inventoryDao.getRecipeItems(
      tenantId,
      recipe.id,
    );
    int total = 0;
    for (final RecipeItemRow line in rItems) {
      final RawIngredientRow? ing = await db.inventoryDao.getIngredient(
        tenantId,
        line.rawIngredientId,
      );
      if (ing == null || ing.deletedAt != null) continue;
      final int perUnitQty = ScaledQty.scaleRecipeQty(
        recipeLineQtyScaled: line.qtyBaseUnits,
        orderQty: 1,
        yieldQtyScaled: recipe.yieldQty,
      );
      total += ScaledQty.computeTotalCostPiasters(
        qtyScaled: perUnitQty,
        unitCostPiastersScaled: ing.wacCostPiastersPerUnit,
      );
    }
    return total;
  }

  Future<List<RawIngredientRow>> listLowStockAlerts(String tenantId) =>
      db.inventoryDao.listLowStockIngredients(tenantId);
}
