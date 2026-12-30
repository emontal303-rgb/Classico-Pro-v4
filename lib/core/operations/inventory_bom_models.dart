import 'package:classico_pro/core/database/app_database.dart';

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
    this.unitCostsPiasters = const <String, int>{},
    this.recipesByMenuItem = const <String, List<RecipeItemRow>>{},
    this.errorMessage,
  });

  final bool isLoading;
  final List<MenuItemRow> menuItems;
  final List<RawIngredientRow> ingredients;
  final Set<String> lowStockIds;
  final Map<String, int> unitCostsPiasters;
  final Map<String, List<RecipeItemRow>> recipesByMenuItem;
  final String? errorMessage;

  RawIngredientRow? findIngredient(String id) {
    for (final RawIngredientRow ing in ingredients) {
      if (ing.id == id) return ing;
    }
    return null;
  }

  InventoryBomState copyWith({
    bool? isLoading,
    List<MenuItemRow>? menuItems,
    List<RawIngredientRow>? ingredients,
    Set<String>? lowStockIds,
    Map<String, int>? unitCostsPiasters,
    Map<String, List<RecipeItemRow>>? recipesByMenuItem,
    String? errorMessage,
    bool clearError = false,
  }) {
    return InventoryBomState(
      isLoading: isLoading ?? this.isLoading,
      menuItems: menuItems ?? this.menuItems,
      ingredients: ingredients ?? this.ingredients,
      lowStockIds: lowStockIds ?? this.lowStockIds,
      unitCostsPiasters: unitCostsPiasters ?? this.unitCostsPiasters,
      recipesByMenuItem: recipesByMenuItem ?? this.recipesByMenuItem,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}
