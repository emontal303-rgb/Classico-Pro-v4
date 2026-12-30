import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/tables/inventory_and_lounge_tables.dart';
import 'package:drift/drift.dart';

part 'inventory_dao.g.dart';

/// Tenant-scoped data access for raw ingredients (`g`/`ml`/`pcs`), menu items,
/// BOM recipes, and immutable `stock_movements`.
@DriftAccessor(
  tables: <Type>[
    RawIngredients,
    MenuItems,
    Recipes,
    RecipeItems,
    StockMovements,
  ],
)
class InventoryDao extends DatabaseAccessor<AppDatabase>
    with _$InventoryDaoMixin {
  InventoryDao(super.attachedDatabase);

  Future<RawIngredientRow?> getIngredient(String tenantId, String id) {
    return (select(rawIngredients)
          ..where(
            ($RawIngredientsTable t) =>
                t.tenantId.equals(tenantId) & t.id.equals(id),
          ))
        .getSingleOrNull();
  }

  Future<void> insertIngredient(RawIngredientsCompanion row) =>
      into(rawIngredients).insert(row);

  Future<void> updateIngredientStockAndWac({
    required String tenantId,
    required String id,
    required int currentQtyScaled,
    required int wacCostScaled,
  }) {
    return (update(rawIngredients)
          ..where(
            ($RawIngredientsTable t) =>
                t.tenantId.equals(tenantId) & t.id.equals(id),
          ))
        .write(
      RawIngredientsCompanion(
        currentQty: Value<int>(currentQtyScaled),
        wacCostPiastersPerUnit: Value<int>(wacCostScaled),
        updatedAt: Value<DateTime>(DateTime.now().toUtc()),
      ),
    );
  }

  /// Indexed query returning active ingredients at or below `min_threshold`.
  Future<List<RawIngredientRow>> listLowStockIngredients(String tenantId) {
    return (select(rawIngredients)
          ..where(
            ($RawIngredientsTable t) =>
                t.tenantId.equals(tenantId) &
                t.deletedAt.isNull() &
                t.isActive.equals(true) &
                t.minThreshold.isBiggerThanValue(0) &
                t.currentQty.isSmallerOrEqual(t.minThreshold),
          )
          ..orderBy(<OrderClauseGenerator<$RawIngredientsTable>>[
            ($RawIngredientsTable t) => OrderingTerm.asc(t.name),
          ]))
        .get();
  }

  Future<MenuItemRow?> getMenuItem(String tenantId, String id) {
    return (select(menuItems)
          ..where(
            ($MenuItemsTable t) =>
                t.tenantId.equals(tenantId) & t.id.equals(id),
          ))
        .getSingleOrNull();
  }

  Future<void> insertMenuItem(MenuItemsCompanion row) =>
      into(menuItems).insert(row);

  Future<RecipeRow?> getRecipeForMenuItem(String tenantId, String menuItemId) {
    return (select(recipes)
          ..where(
            ($RecipesTable t) =>
                t.tenantId.equals(tenantId) &
                t.menuItemId.equals(menuItemId) &
                t.deletedAt.isNull(),
          ))
        .getSingleOrNull();
  }

  Future<void> insertRecipe(RecipesCompanion row) => into(recipes).insert(row);

  Future<void> insertRecipeItem(RecipeItemsCompanion row) =>
      into(recipeItems).insert(row);

  Future<List<RecipeItemRow>> getRecipeItems(String tenantId, String recipeId) {
    return (select(recipeItems)
          ..where(
            ($RecipeItemsTable t) =>
                t.tenantId.equals(tenantId) &
                t.recipeId.equals(recipeId) &
                t.deletedAt.isNull(),
          ))
        .get();
  }

  Future<void> insertStockMovement(StockMovementsCompanion row) =>
      into(stockMovements).insert(row);

  Future<List<StockMovementRow>> listMovementsForSource({
    required String tenantId,
    required String sourceEntityType,
    required String sourceEntityId,
  }) {
    return (select(stockMovements)
          ..where(
            ($StockMovementsTable t) =>
                t.tenantId.equals(tenantId) &
                t.sourceEntityType.equals(sourceEntityType) &
                t.sourceEntityId.equals(sourceEntityId),
          )
          ..orderBy(<OrderClauseGenerator<$StockMovementsTable>>[
            ($StockMovementsTable t) => OrderingTerm.asc(t.createdAt),
          ]))
        .get();
  }

  Future<StockMovementRow?> getMovement(String tenantId, String id) {
    return (select(stockMovements)
          ..where(
            ($StockMovementsTable t) =>
                t.tenantId.equals(tenantId) & t.id.equals(id),
          ))
        .getSingleOrNull();
  }

  Future<List<StockMovementRow>> listMovementsForIngredient(
    String tenantId,
    String ingredientId,
  ) {
    return (select(stockMovements)
          ..where(
            ($StockMovementsTable t) =>
                t.tenantId.equals(tenantId) &
                t.rawIngredientId.equals(ingredientId),
          )
          ..orderBy(<OrderClauseGenerator<$StockMovementsTable>>[
            ($StockMovementsTable t) => OrderingTerm.desc(t.createdAt),
          ]))
        .get();
  }
}
