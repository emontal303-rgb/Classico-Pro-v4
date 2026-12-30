import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/accounting/posting_service.dart';
import 'package:classico_pro/core/accounting/scaled_qty.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/inventory/recipe_models.dart';
import 'package:drift/drift.dart';

/// Resolves BOM recipes, direct-stock items, and modifiers into exact
/// base-unit (`g`/`ml`/`pcs`) stock deductions and immutable COGS movements.
Future<StockDeductionResult> executeOrderBomDeductions({
  required AppDatabase db,
  required PostingService posting,
  required String tenantId,
  required String? branchId,
  required List<OrderDeductionLine> lines,
  required String sourceEntityType,
  required String sourceEntityId,
  required String processedByUserId,
  DateTime? occurredAtUtc,
}) async {
  final DateTime whenUtc = (occurredAtUtc ?? DateTime.now()).toUtc();
  int totalCogs = 0;
  final List<String> movementIds = <String>[];
  final Set<String> negativeIds = <String>{};

  await db.transaction(() async {
    final Map<String, int> deductionsByIng = await _aggregateDeductions(
      db: db,
      tenantId: tenantId,
      lines: lines,
    );

    for (final MapEntry<String, int> entry in deductionsByIng.entries) {
      final String ingId = entry.key;
      final int deductScaled = entry.value;
      if (deductScaled <= 0) continue;

      final RawIngredientRow? ing = await db.inventoryDao.getIngredient(
        tenantId,
        ingId,
      );
      if (ing == null || ing.deletedAt != null) continue;

      final int lineCost = ScaledQty.computeTotalCostPiasters(
        qtyScaled: deductScaled,
        unitCostPiastersScaled: ing.wacCostPiastersPerUnit,
      );
      final int nextQty = ing.currentQty - deductScaled;
      if (nextQty < 0) negativeIds.add(ingId);

      final String movId = posting.newId();
      await db.inventoryDao.insertStockMovement(
        StockMovementsCompanion.insert(
          id: movId,
          tenantId: tenantId,
          branchId: Value<String?>(branchId),
          rawIngredientId: ingId,
          movementType: 'sale_deduction',
          qtyDelta: -deductScaled,
          unitCostPiasters: Value<int>(ing.wacCostPiastersPerUnit),
          totalCostPiasters: Value<int>(lineCost),
          sourceEntityType: Value<String?>(sourceEntityType),
          sourceEntityId: Value<String?>(sourceEntityId),
          processedByUserId: Value<String?>(processedByUserId),
          notes: const Value<String>('خصم وصفة/بيع تلقائي'),
          createdAt: Value<DateTime>(whenUtc),
          updatedAt: Value<DateTime>(whenUtc),
        ),
      );
      await db.inventoryDao.updateIngredientStockAndWac(
        tenantId: tenantId,
        id: ingId,
        currentQtyScaled: nextQty,
        wacCostScaled: ing.wacCostPiastersPerUnit,
      );
      movementIds.add(movId);
      totalCogs += lineCost;
    }
  });

  return StockDeductionResult(
    totalCogsPiasters: totalCogs,
    movementIds: movementIds,
    wentNegativeIngredientIds: negativeIds.toList(growable: false),
  );
}

Future<Map<String, int>> _aggregateDeductions({
  required AppDatabase db,
  required String tenantId,
  required List<OrderDeductionLine> lines,
}) async {
  final Map<String, int> deductionsByIng = <String, int>{};

  for (final OrderDeductionLine line in lines) {
    if (line.menuItemId == null || line.qty <= 0) continue;
    final MenuItemRow? item = await db.inventoryDao.getMenuItem(
      tenantId,
      line.menuItemId!,
    );
    if (item == null || item.deletedAt != null) continue;

    if (item.isDirectStock && item.directIngredientId != null) {
      final int deduct = line.qty * ScaledQty.scale;
      deductionsByIng[item.directIngredientId!] =
          (deductionsByIng[item.directIngredientId!] ?? 0) + deduct;
      continue;
    }

    final RecipeRow? recipe = await db.inventoryDao.getRecipeForMenuItem(
      tenantId,
      item.id,
    );
    if (recipe == null) continue;
    final List<RecipeItemRow> rItems = await db.inventoryDao.getRecipeItems(
      tenantId,
      recipe.id,
    );

    int globalMultiplier = ScaledQty.scale;
    final Set<String> excludedIngs = <String>{};
    final Map<String, int> perIngMultipliers = <String, int>{};
    final Map<String, int> addDeltas = <String, int>{};

    for (final RecipeModifier mod in line.modifiers) {
      if (mod.rawIngredientId == null &&
          mod.multiplierScaled != ScaledQty.scale &&
          mod.multiplierScaled > 0) {
        globalMultiplier = Money.divRoundHalfUp(
          BigInt.from(globalMultiplier) * BigInt.from(mod.multiplierScaled),
          ScaledQty.scaleBig,
        ).toInt();
      } else if (mod.rawIngredientId != null) {
        final String id = mod.rawIngredientId!;
        if (mod.excludeIngredient) {
          excludedIngs.add(id);
          addDeltas.remove(id); // Exclude overrides prior add delta (fixes S3-M2).
        } else {
          if (mod.multiplierScaled != ScaledQty.scale &&
              mod.multiplierScaled > 0) {
            final int prev = perIngMultipliers[id] ?? ScaledQty.scale;
            perIngMultipliers[id] = Money.divRoundHalfUp(
              BigInt.from(prev) * BigInt.from(mod.multiplierScaled),
              ScaledQty.scaleBig,
            ).toInt();
          }
          if (mod.qtyDeltaBaseScaled != 0 && !excludedIngs.contains(id)) {
            addDeltas[id] = (addDeltas[id] ?? 0) + mod.qtyDeltaBaseScaled;
          }
        }
      }
    }

    for (final RecipeItemRow rItem in rItems) {
      final String id = rItem.rawIngredientId;
      if (excludedIngs.contains(id)) continue;
      final int localMult = perIngMultipliers[id] ?? ScaledQty.scale;
      final int effectiveMult = Money.divRoundHalfUp(
        BigInt.from(globalMultiplier) * BigInt.from(localMult),
        ScaledQty.scaleBig,
      ).toInt();
      int perOrder = ScaledQty.scaleRecipeQty(
        recipeLineQtyScaled: rItem.qtyBaseUnits,
        orderQty: line.qty,
        yieldQtyScaled: recipe.yieldQty,
        multiplierScaled: effectiveMult,
      );
      perOrder += (addDeltas.remove(id) ?? 0) * line.qty;
      if (perOrder > 0) {
        deductionsByIng[id] = (deductionsByIng[id] ?? 0) + perOrder;
      }
    }

    for (final MapEntry<String, int> entry in addDeltas.entries) {
      if (excludedIngs.contains(entry.key)) continue;
      final int extraTotal = entry.value * line.qty;
      if (extraTotal > 0) {
        deductionsByIng[entry.key] =
            (deductionsByIng[entry.key] ?? 0) + extraTotal;
      }
    }
  }

  return deductionsByIng;
}
