// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'inventory_dao.dart';

// ignore_for_file: type=lint
mixin _$InventoryDaoMixin on DatabaseAccessor<AppDatabase> {
  $TenantsTable get tenants => attachedDatabase.tenants;
  $BranchesTable get branches => attachedDatabase.branches;
  $RawIngredientsTable get rawIngredients => attachedDatabase.rawIngredients;
  $MenuItemsTable get menuItems => attachedDatabase.menuItems;
  $RecipesTable get recipes => attachedDatabase.recipes;
  $RecipeItemsTable get recipeItems => attachedDatabase.recipeItems;
  $UsersTable get users => attachedDatabase.users;
  $StockMovementsTable get stockMovements => attachedDatabase.stockMovements;
  InventoryDaoManager get managers => InventoryDaoManager(this);
}

class InventoryDaoManager {
  final _$InventoryDaoMixin _db;
  InventoryDaoManager(this._db);
  $$TenantsTableTableManager get tenants =>
      $$TenantsTableTableManager(_db.attachedDatabase, _db.tenants);
  $$BranchesTableTableManager get branches =>
      $$BranchesTableTableManager(_db.attachedDatabase, _db.branches);
  $$RawIngredientsTableTableManager get rawIngredients =>
      $$RawIngredientsTableTableManager(
        _db.attachedDatabase,
        _db.rawIngredients,
      );
  $$MenuItemsTableTableManager get menuItems =>
      $$MenuItemsTableTableManager(_db.attachedDatabase, _db.menuItems);
  $$RecipesTableTableManager get recipes =>
      $$RecipesTableTableManager(_db.attachedDatabase, _db.recipes);
  $$RecipeItemsTableTableManager get recipeItems =>
      $$RecipeItemsTableTableManager(_db.attachedDatabase, _db.recipeItems);
  $$UsersTableTableManager get users =>
      $$UsersTableTableManager(_db.attachedDatabase, _db.users);
  $$StockMovementsTableTableManager get stockMovements =>
      $$StockMovementsTableTableManager(
        _db.attachedDatabase,
        _db.stockMovements,
      );
}
