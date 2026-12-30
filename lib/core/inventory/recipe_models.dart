import 'package:classico_pro/core/accounting/scaled_qty.dart';

/// Modifier attached to a recipe order line (e.g., extra sugar, no milk, x2).
class RecipeModifier {
  const RecipeModifier({
    required this.id,
    required this.name,
    this.rawIngredientId,
    this.qtyDeltaBaseScaled = 0,
    this.excludeIngredient = false,
    this.multiplierScaled = ScaledQty.scale,
    this.priceDeltaPiasters = 0,
  });

  final String id;
  final String name;
  final String? rawIngredientId;
  final int qtyDeltaBaseScaled;
  final bool excludeIngredient;
  final int multiplierScaled;
  final int priceDeltaPiasters;

  factory RecipeModifier.fromJson(Map<String, dynamic> json) {
    final Object? rawDelta = json['qty_delta_base'];
    final int deltaScaled = rawDelta is num
        ? ScaledQty.parse(rawDelta.toString()).scaled
        : (rawDelta is String ? ScaledQty.parse(rawDelta).scaled : 0);

    final Object? rawMult = json['multiplier'];
    final int multScaled = rawMult is num
        ? ScaledQty.parse(rawMult.toString()).scaled
        : (rawMult is String
              ? ScaledQty.parse(rawMult).scaled
              : ScaledQty.scale);

    return RecipeModifier(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      rawIngredientId: json['raw_ingredient_id']?.toString(),
      qtyDeltaBaseScaled: deltaScaled,
      excludeIngredient:
          json['replace_mode'] == 'exclude' || json['exclude'] == true,
      multiplierScaled: multScaled > 0 ? multScaled : ScaledQty.scale,
      priceDeltaPiasters: (json['price_delta_piasters'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Request line passed to BOM deduction when closing/crediting an order.
class OrderDeductionLine {
  const OrderDeductionLine({
    required this.menuItemId,
    required this.qty,
    this.modifiers = const <RecipeModifier>[],
  });

  final String? menuItemId;
  final int qty;
  final List<RecipeModifier> modifiers;
}

class StockPurchaseResult {
  const StockPurchaseResult({
    required this.movementId,
    required this.addedBaseQtyScaled,
    required this.previousWacScaled,
    required this.newWacScaled,
    required this.newCurrentQtyScaled,
    required this.totalCostPiasters,
  });

  final String movementId;
  final int addedBaseQtyScaled;
  final int previousWacScaled;
  final int newWacScaled;
  final int newCurrentQtyScaled;
  final int totalCostPiasters;
}

class StockDeductionResult {
  const StockDeductionResult({
    required this.totalCogsPiasters,
    required this.movementIds,
    required this.wentNegativeIngredientIds,
  });

  final int totalCogsPiasters;
  final List<String> movementIds;
  final List<String> wentNegativeIngredientIds;
}

class StocktakeResult {
  const StocktakeResult({
    this.movementId,
    required this.qtyDeltaScaled,
    required this.costDeltaPiasters,
  });

  final String? movementId;
  final int qtyDeltaScaled;
  final int costDeltaPiasters;
}
