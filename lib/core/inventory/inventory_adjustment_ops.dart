import 'package:classico_pro/core/accounting/accounting_exception.dart';
import 'package:classico_pro/core/accounting/ledger_account_codes.dart';
import 'package:classico_pro/core/accounting/posting_service.dart';
import 'package:classico_pro/core/accounting/scaled_qty.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/inventory/recipe_models.dart';
import 'package:drift/drift.dart';

/// Inventory waste and stocktake adjustment operations posting exact variance
/// movements, `stocktake_adjust` journal entries (`5020` ↔ `1100`), and audits.
class InventoryAdjustmentOps {
  const InventoryAdjustmentOps(this.db, this.posting);

  final AppDatabase db;
  final PostingService posting;

  Future<({String movementId, int wasteCostPiasters})> recordWaste({
    required String tenantId,
    String? branchId,
    required String rawIngredientId,
    required ScaledQty inputQty,
    required String inputUnit,
    required String processedByUserId,
    String notes = '',
    DateTime? occurredAtUtc,
  }) async {
    if (processedByUserId.trim().isEmpty) {
      throw const AccountingException(
        'MISSING_ACTOR',
        'يجب تحديد الموظف المسؤول عن تسجيل الهالك.',
      );
    }
    final DateTime whenUtc = (occurredAtUtc ?? DateTime.now()).toUtc();
    late String movId;
    int wasteCost = 0;

    await db.transaction(() async {
      final RawIngredientRow? ing = await db.inventoryDao.getIngredient(
        tenantId,
        rawIngredientId,
      );
      if (ing == null || ing.deletedAt != null) {
        throw const AccountingException('INGREDIENT_NOT_FOUND', 'الخامة غير موجودة.');
      }
      final int qtyScaled = UnitConverter.toBaseQtyScaled(
        inputQty: inputQty,
        inputUnit: inputUnit,
        baseUnit: ing.baseUnit,
      );
      if (qtyScaled <= 0) {
        throw const AccountingException(
          'INVALID_QTY',
          'الكمية المحوّلة للهالك يجب أن تكون أكبر من صفر.',
        );
      }
      wasteCost = ScaledQty.computeTotalCostPiasters(
        qtyScaled: qtyScaled,
        unitCostPiastersScaled: ing.wacCostPiastersPerUnit,
      );
      movId = posting.newId();
      await db.inventoryDao.insertStockMovement(
        StockMovementsCompanion.insert(
          id: movId,
          tenantId: tenantId,
          branchId: Value<String?>(branchId),
          rawIngredientId: rawIngredientId,
          movementType: 'waste',
          qtyDelta: -qtyScaled,
          unitCostPiasters: Value<int>(ing.wacCostPiastersPerUnit),
          totalCostPiasters: Value<int>(wasteCost),
          sourceEntityType: const Value<String?>('waste'),
          sourceEntityId: Value<String?>(movId),
          processedByUserId: Value<String?>(processedByUserId),
          notes: Value<String>(notes.isEmpty ? 'هالك/تالف' : notes),
          createdAt: Value<DateTime>(whenUtc),
          updatedAt: Value<DateTime>(whenUtc),
        ),
      );
      await db.inventoryDao.updateIngredientStockAndWac(
        tenantId: tenantId,
        id: rawIngredientId,
        currentQtyScaled: ing.currentQty - qtyScaled,
        wacCostScaled: ing.wacCostPiastersPerUnit,
      );
      if (wasteCost > 0) {
        await posting.postEntry(
          tenantId: tenantId,
          branchId: branchId,
          entryKind: 'waste',
          sourceEntityType: 'stock_movement',
          sourceEntityId: movId,
          processedByUserId: processedByUserId,
          memo: notes.isEmpty ? 'هالك خامة: ${ing.name}' : notes,
          postedAtUtc: whenUtc,
          lines: <JournalLineDraft>[
            JournalLineDraft(
              accountCode: LedgerAccountCodes.waste,
              amountPiasters: wasteCost,
            ),
            JournalLineDraft(
              accountCode: LedgerAccountCodes.rawInventory,
              amountPiasters: -wasteCost,
            ),
          ],
        );
      }
      await posting.writeAuditLog(
        tenantId: tenantId,
        branchId: branchId,
        actorUserId: processedByUserId,
        action: 'stock_waste_recorded',
        severity: 'warning',
        entityType: 'raw_ingredient',
        entityId: rawIngredientId,
        summary: 'تسجيل هالك ${ing.name} (${ScaledQty.fromScaled(qtyScaled).toDecimal4()} ${ing.baseUnit})',
        createdAtUtc: whenUtc,
      );
    });

    return (movementId: movId, wasteCostPiasters: wasteCost);
  }

  Future<StocktakeResult> adjustStocktake({
    required String tenantId,
    String? branchId,
    required String rawIngredientId,
    required ScaledQty countedBaseQty,
    required String processedByUserId,
    String notes = '',
    DateTime? occurredAtUtc,
  }) async {
    if (processedByUserId.trim().isEmpty) {
      throw const AccountingException(
        'MISSING_ACTOR',
        'يجب تحديد الموظف المسؤول عن تسوية الجرد.',
      );
    }
    if (countedBaseQty.scaled < 0) {
      throw const AccountingException(
        'INVALID_QTY',
        'الكمية الفعلية في الجرد لا يمكن أن تكون سالبة.',
      );
    }
    final DateTime whenUtc = (occurredAtUtc ?? DateTime.now()).toUtc();
    late StocktakeResult result;

    await db.transaction(() async {
      final RawIngredientRow? ing = await db.inventoryDao.getIngredient(
        tenantId,
        rawIngredientId,
      );
      if (ing == null || ing.deletedAt != null) {
        throw const AccountingException('INGREDIENT_NOT_FOUND', 'الخامة غير موجودة.');
      }
      final int deltaScaled = countedBaseQty.scaled - ing.currentQty;
      if (deltaScaled == 0) {
        result = const StocktakeResult(qtyDeltaScaled: 0, costDeltaPiasters: 0);
        return;
      }

      final int costDelta = ScaledQty.computeTotalCostPiasters(
        qtyScaled: deltaScaled.abs(),
        unitCostPiastersScaled: ing.wacCostPiastersPerUnit,
      );
      final String movId = posting.newId();
      await db.inventoryDao.insertStockMovement(
        StockMovementsCompanion.insert(
          id: movId,
          tenantId: tenantId,
          branchId: Value<String?>(branchId),
          rawIngredientId: rawIngredientId,
          movementType: 'stocktake_adjust',
          qtyDelta: deltaScaled,
          unitCostPiasters: Value<int>(ing.wacCostPiastersPerUnit),
          totalCostPiasters: Value<int>(
            deltaScaled > 0 ? costDelta : -costDelta,
          ),
          sourceEntityType: const Value<String?>('stocktake'),
          sourceEntityId: Value<String?>(movId),
          processedByUserId: Value<String?>(processedByUserId),
          notes: Value<String>(notes.isEmpty ? 'تسوية جرد' : notes),
          createdAt: Value<DateTime>(whenUtc),
          updatedAt: Value<DateTime>(whenUtc),
        ),
      );
      await db.inventoryDao.updateIngredientStockAndWac(
        tenantId: tenantId,
        id: rawIngredientId,
        currentQtyScaled: countedBaseQty.scaled,
        wacCostScaled: ing.wacCostPiastersPerUnit,
      );
      if (costDelta > 0) {
        final bool surplus = deltaScaled > 0;
        await posting.postEntry(
          tenantId: tenantId,
          branchId: branchId,
          entryKind: 'stocktake_adjust',
          sourceEntityType: 'stock_movement',
          sourceEntityId: movId,
          processedByUserId: processedByUserId,
          memo: surplus ? 'زيادة جرد: ${ing.name}' : 'عجز جرد: ${ing.name}',
          postedAtUtc: whenUtc,
          lines: <JournalLineDraft>[
            JournalLineDraft(
              accountCode: surplus
                  ? LedgerAccountCodes.rawInventory
                  : LedgerAccountCodes.waste,
              amountPiasters: costDelta,
            ),
            JournalLineDraft(
              accountCode: surplus
                  ? LedgerAccountCodes.waste
                  : LedgerAccountCodes.rawInventory,
              amountPiasters: -costDelta,
            ),
          ],
        );
      }
      await posting.writeAuditLog(
        tenantId: tenantId,
        branchId: branchId,
        actorUserId: processedByUserId,
        action: 'stocktake_adjusted',
        severity: 'warning',
        entityType: 'raw_ingredient',
        entityId: rawIngredientId,
        summary: 'تسوية جرد ${ing.name} (فرق: ${ScaledQty.fromScaled(deltaScaled).toDecimal4()} ${ing.baseUnit})',
        createdAtUtc: whenUtc,
      );

      result = StocktakeResult(
        movementId: movId,
        qtyDeltaScaled: deltaScaled,
        costDeltaPiasters: deltaScaled > 0 ? costDelta : -costDelta,
      );
    });

    return result;
  }
}
