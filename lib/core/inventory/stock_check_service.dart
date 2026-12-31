import 'package:classico_pro/core/accounting/scaled_qty.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/inventory/display_unit_store.dart';
import 'package:classico_pro/core/inventory/unit_catalog.dart';

class StockWarningItem {
  const StockWarningItem({
    required this.ingredientName,
    required this.unitLabel,
    required this.currentQtyScaled,
    required this.neededQtyScaled,
    required this.projectedQtyScaled,
  });

  final String ingredientName;
  final String unitLabel;
  final int currentQtyScaled;
  final int neededQtyScaled;
  final int projectedQtyScaled;
}

class StockWarningReport {
  const StockWarningReport({
    required this.menuItemName,
    required this.shortages,
  });

  final String menuItemName;
  final List<StockWarningItem> shortages;

  bool get hasWarning => shortages.isNotEmpty;

  String toArabicMessage() {
    if (shortages.isEmpty) return '';
    if (shortages.length == 1) {
      final StockWarningItem s = shortages.first;
      return '«${s.ingredientName}» رصيده غير كافٍ '
          '(المتاح: ${UnitCatalog.formatQty(s.currentQtyScaled)} ${s.unitLabel}'
          ' · المطلوب: ${UnitCatalog.formatQty(s.neededQtyScaled)} ${s.unitLabel}) '
          '— تم تنفيذ الطلب وسيُسجّل بالسالب لحين التسوية.';
    }
    final String summary = shortages
        .take(3)
        .map(
          (StockWarningItem s) =>
              '${s.ingredientName} (${UnitCatalog.formatQty(s.currentQtyScaled)} ${s.unitLabel})',
        )
        .join('، ');
    final String extra = shortages.length > 3 ? ' +${shortages.length - 3}' : '';
    return 'مخزون غير كافٍ لـ ($summary$extra) — تم تنفيذ الطلب وسيُسجّل بالسالب لحين التسوية.';
  }
}

/// Non-blocking pre-order stock check for Room & Lounge orders.
/// Never prevents the cashier from completing a sale during peak hours.
abstract final class StockCheckService {
  static Future<StockWarningReport> checkOrderItem({
    required AppDatabase db,
    required String tenantId,
    required MenuItemRow menuItem,
    required int qty,
  }) async {
    if (qty <= 0) {
      return StockWarningReport(
        menuItemName: menuItem.name,
        shortages: const <StockWarningItem>[],
      );
    }

    final Map<String, String> displayUnits = await DisplayUnitStore.load(
      db,
      tenantId,
    );
    final List<StockWarningItem> shortages = <StockWarningItem>[];

    if (menuItem.isDirectStock && menuItem.directIngredientId != null) {
      final RawIngredientRow? ing = await db.inventoryDao.getIngredient(
        tenantId,
        menuItem.directIngredientId!,
      );
      if (ing != null && ing.deletedAt == null) {
        final int needed = qty * ScaledQty.scale;
        final int projected = ing.currentQty - needed;
        if (projected < 0) {
          shortages.add(
            StockWarningItem(
              ingredientName: ing.name,
              unitLabel: UnitCatalog.labelFor(
                displayUnits[ing.id],
                ing.baseUnit,
              ),
              currentQtyScaled: ing.currentQty,
              neededQtyScaled: needed,
              projectedQtyScaled: projected,
            ),
          );
        }
      }
      return StockWarningReport(
        menuItemName: menuItem.name,
        shortages: shortages,
      );
    }

    final RecipeRow? recipe = await db.inventoryDao.getRecipeForMenuItem(
      tenantId,
      menuItem.id,
    );
    if (recipe == null) {
      return StockWarningReport(
        menuItemName: menuItem.name,
        shortages: const <StockWarningItem>[],
      );
    }
    final List<RecipeItemRow> rItems = await db.inventoryDao.getRecipeItems(
      tenantId,
      recipe.id,
    );
    for (final RecipeItemRow rItem in rItems) {
      final RawIngredientRow? ing = await db.inventoryDao.getIngredient(
        tenantId,
        rItem.rawIngredientId,
      );
      if (ing == null || ing.deletedAt != null) continue;
      final int needed = ScaledQty.scaleRecipeQty(
        recipeLineQtyScaled: rItem.qtyBaseUnits,
        orderQty: qty,
        yieldQtyScaled: recipe.yieldQty,
      );
      final int projected = ing.currentQty - needed;
      if (projected < 0) {
        shortages.add(
          StockWarningItem(
            ingredientName: ing.name,
            unitLabel: UnitCatalog.labelFor(displayUnits[ing.id], ing.baseUnit),
            currentQtyScaled: ing.currentQty,
            neededQtyScaled: needed,
            projectedQtyScaled: projected,
          ),
        );
      }
    }

    return StockWarningReport(
      menuItemName: menuItem.name,
      shortages: shortages,
    );
  }
}
