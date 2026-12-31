import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/inventory/unit_catalog.dart';

class RecipeLineDraft {
  const RecipeLineDraft({
    required this.rawIngredientId,
    required this.qtyBaseUnitsScaled,
  });

  final String rawIngredientId;
  final int qtyBaseUnitsScaled;
}

class InventoryBomState {
  const InventoryBomState({
    this.isLoading = false,
    this.menuItems = const <MenuItemRow>[],
    this.ingredients = const <RawIngredientRow>[],
    this.lowStockIds = const <String>{},
    this.negativeStockIds = const <String>{},
    this.unitCostsPiasters = const <String, int>{},
    this.recipesByMenuItem = const <String, List<RecipeItemRow>>{},
    this.displayUnits = const <String, String>{},
    this.menuItemsByIngredient = const <String, List<MenuItemRow>>{},
    this.errorMessage,
  });

  final bool isLoading;
  final List<MenuItemRow> menuItems;
  final List<RawIngredientRow> ingredients;
  final Set<String> lowStockIds;
  final Set<String> negativeStockIds;
  final Map<String, int> unitCostsPiasters;
  final Map<String, List<RecipeItemRow>> recipesByMenuItem;
  final Map<String, String> displayUnits;
  final Map<String, List<MenuItemRow>> menuItemsByIngredient;
  final String? errorMessage;

  RawIngredientRow? findIngredient(String id) {
    for (final RawIngredientRow ing in ingredients) {
      if (ing.id == id) return ing;
    }
    return null;
  }

  String displayUnitKeyFor(RawIngredientRow ing) =>
      displayUnits[ing.id] ?? ing.baseUnit;

  String unitLabelFor(RawIngredientRow ing) =>
      UnitCatalog.labelFor(displayUnits[ing.id], ing.baseUnit);

  String formatQtyFor(RawIngredientRow ing) =>
      UnitCatalog.formatWithUnit(ing.currentQty, displayUnits[ing.id], ing.baseUnit);

  List<MenuItemRow> usedInMenuItems(String ingredientId) =>
      menuItemsByIngredient[ingredientId] ?? const <MenuItemRow>[];

  InventoryBomState copyWith({
    bool? isLoading,
    List<MenuItemRow>? menuItems,
    List<RawIngredientRow>? ingredients,
    Set<String>? lowStockIds,
    Set<String>? negativeStockIds,
    Map<String, int>? unitCostsPiasters,
    Map<String, List<RecipeItemRow>>? recipesByMenuItem,
    Map<String, String>? displayUnits,
    Map<String, List<MenuItemRow>>? menuItemsByIngredient,
    String? errorMessage,
    bool clearError = false,
  }) {
    return InventoryBomState(
      isLoading: isLoading ?? this.isLoading,
      menuItems: menuItems ?? this.menuItems,
      ingredients: ingredients ?? this.ingredients,
      lowStockIds: lowStockIds ?? this.lowStockIds,
      negativeStockIds: negativeStockIds ?? this.negativeStockIds,
      unitCostsPiasters: unitCostsPiasters ?? this.unitCostsPiasters,
      recipesByMenuItem: recipesByMenuItem ?? this.recipesByMenuItem,
      displayUnits: displayUnits ?? this.displayUnits,
      menuItemsByIngredient:
          menuItemsByIngredient ?? this.menuItemsByIngredient,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}
