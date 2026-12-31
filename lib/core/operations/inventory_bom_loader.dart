import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/inventory/display_unit_store.dart';
import 'package:classico_pro/core/inventory/inventory_bom_service.dart';
import 'package:classico_pro/core/operations/default_menu_seed.dart';
import 'package:classico_pro/core/operations/inventory_bom_models.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

/// Loads menu items, raw ingredients, display units, low/negative stock sets,
/// reverse `ingredient -> menuItems` map, and unit costs in one pass.
Future<InventoryBomState> loadInventoryBomState({
  required AppDatabase db,
  required InventoryBomService bomService,
  required Uuid uuid,
  required String tenantId,
}) async {
  await seedDefaultMenuItemsIfEmpty(db: db, uuid: uuid, tenantId: tenantId);
  final List<MenuItemRow> items =
      await (db.select(db.menuItems)
            ..where(
              ($MenuItemsTable t) =>
                  t.tenantId.equals(tenantId) &
                  t.deletedAt.isNull() &
                  t.isActive.equals(true),
            )
            ..orderBy(<OrderingTerm Function($MenuItemsTable)>[
              ($MenuItemsTable t) => OrderingTerm.asc(t.name),
            ]))
          .get();
  final List<RawIngredientRow> ings =
      await (db.select(db.rawIngredients)
            ..where(
              ($RawIngredientsTable t) =>
                  t.tenantId.equals(tenantId) &
                  t.deletedAt.isNull() &
                  t.isActive.equals(true),
            )
            ..orderBy(<OrderingTerm Function($RawIngredientsTable)>[
              ($RawIngredientsTable t) => OrderingTerm.asc(t.name),
            ]))
          .get();
  final List<RawIngredientRow> lowStock = await bomService.listLowStockAlerts(
    tenantId,
  );
  final Map<String, String> displayUnits = await DisplayUnitStore.load(
    db,
    tenantId,
  );

  final Map<String, List<RecipeItemRow>> recipesMap =
      <String, List<RecipeItemRow>>{};
  final Map<String, List<MenuItemRow>> usedByIng =
      <String, List<MenuItemRow>>{};
  final Map<String, int> costs = <String, int>{};

  for (final MenuItemRow item in items) {
    if (item.isDirectStock && item.directIngredientId != null) {
      usedByIng
          .putIfAbsent(item.directIngredientId!, () => <MenuItemRow>[])
          .add(item);
    }
    final RecipeRow? recipe = await db.inventoryDao.getRecipeForMenuItem(
      tenantId,
      item.id,
    );
    if (recipe != null) {
      final List<RecipeItemRow> rItems = await db.inventoryDao.getRecipeItems(
        tenantId,
        recipe.id,
      );
      recipesMap[item.id] = rItems;
      for (final RecipeItemRow r in rItems) {
        final List<MenuItemRow> list = usedByIng.putIfAbsent(
          r.rawIngredientId,
          () => <MenuItemRow>[],
        );
        if (list.every((MenuItemRow m) => m.id != item.id)) {
          list.add(item);
        }
      }
    }
    costs[item.id] = await bomService.calculateMenuItemCostPiasters(
      tenantId,
      item.id,
    );
  }

  final Set<String> negativeIds = ings
      .where((RawIngredientRow i) => i.currentQty < 0)
      .map((RawIngredientRow i) => i.id)
      .toSet();

  return InventoryBomState(
    isLoading: false,
    menuItems: items,
    ingredients: ings,
    lowStockIds: lowStock.map((RawIngredientRow r) => r.id).toSet(),
    negativeStockIds: negativeIds,
    unitCostsPiasters: costs,
    recipesByMenuItem: recipesMap,
    displayUnits: displayUnits,
    menuItemsByIngredient: usedByIng,
  );
}
