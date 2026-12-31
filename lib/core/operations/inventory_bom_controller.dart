import 'package:classico_pro/core/accounting/accounting_exception.dart';
import 'package:classico_pro/core/accounting/scaled_qty.dart';
import 'package:classico_pro/core/catalog/menu_category_catalog.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/inventory/display_unit_store.dart';
import 'package:classico_pro/core/inventory/unit_catalog.dart';
import 'package:classico_pro/core/operations/inventory_bom_loader.dart';
import 'package:classico_pro/core/operations/inventory_bom_models.dart';
import 'package:classico_pro/core/operations/operations_providers.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

export 'package:classico_pro/core/operations/inventory_bom_models.dart';

/// Shared Riverpod v3 controller for Menu Items, Raw Ingredients, and BOM.
class InventoryBomController extends Notifier<InventoryBomState> {
  static const Uuid _uuid = Uuid();

  @override
  InventoryBomState build() => const InventoryBomState();

  AppDatabase get _db => ref.read(appDatabaseProvider);
  StaffSession? get _staff => ref.read(activeStaffSessionProvider);

  Future<void> refresh() async {
    final StaffSession? staff = _staff;
    if (staff == null) return;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final InventoryBomState next = await loadInventoryBomState(
        db: _db,
        bomService: ref.read(inventoryBomServiceProvider),
        uuid: _uuid,
        tenantId: staff.tenantId,
      );
      if (!ref.mounted) return;
      state = next;
    } on Exception catch (e) {
      if (ref.mounted) {
        state = state.copyWith(isLoading: false, errorMessage: '$e');
      }
    }
  }

  Future<void> saveMenuItem({
    String? existingId,
    required String name,
    required int salePricePiasters,
    String? categoryKey,
    bool isDirectStock = false,
    String? directIngredientId,
  }) async {
    final StaffSession staff = _staff!;
    final String cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw const AccountingException('EMPTY_NAME', 'أدخل اسم الصنف.');
    }
    if (salePricePiasters < 0) {
      throw const AccountingException('INVALID_PRICE', 'السعر لا يمكن أن يكون سالباً.');
    }
    final String resolvedCat =
        (categoryKey == null || categoryKey.isEmpty || categoryKey == 'auto')
        ? MenuCategoryCatalog.inferKeyFromName(cleanName)
        : categoryKey;
    final DateTime nowUtc = DateTime.now().toUtc();

    if (existingId == null) {
      await _db.inventoryDao.insertMenuItem(
        MenuItemsCompanion.insert(
          id: _uuid.v4(),
          tenantId: staff.tenantId,
          name: cleanName,
          categoryKey: Value<String>(resolvedCat),
          salePricePiasters: Value<int>(salePricePiasters),
          isDirectStock: Value<bool>(isDirectStock),
          directIngredientId: Value<String?>(
            isDirectStock ? directIngredientId : null,
          ),
          createdAt: Value<DateTime>(nowUtc),
          updatedAt: Value<DateTime>(nowUtc),
        ),
      );
    } else {
      await (_db.update(_db.menuItems)..where(
            ($MenuItemsTable t) =>
                t.tenantId.equals(staff.tenantId) & t.id.equals(existingId),
          ))
          .write(
            MenuItemsCompanion(
              name: Value<String>(cleanName),
              categoryKey: Value<String>(resolvedCat),
              salePricePiasters: Value<int>(salePricePiasters),
              isDirectStock: Value<bool>(isDirectStock),
              directIngredientId: Value<String?>(
                isDirectStock ? directIngredientId : null,
              ),
              updatedAt: Value<DateTime>(nowUtc),
            ),
          );
    }
    await refresh();
  }

  Future<void> bulkDeleteMenuItems(Iterable<String> ids) async {
    final StaffSession staff = _staff!;
    final List<String> list = ids.toList(growable: false);
    if (list.isEmpty) return;
    final DateTime nowUtc = DateTime.now().toUtc();
    await (_db.update(_db.menuItems)..where(
          ($MenuItemsTable t) =>
              t.tenantId.equals(staff.tenantId) & t.id.isIn(list),
        ))
        .write(
          MenuItemsCompanion(
            isActive: const Value<bool>(false),
            deletedAt: Value<DateTime>(nowUtc),
            updatedAt: Value<DateTime>(nowUtc),
          ),
        );
    await refresh();
  }

  Future<void> saveIngredient({
    String? existingId,
    required String name,
    required String baseUnit,
    String? displayUnitKey,
    required int minThresholdScaled,
  }) async {
    final StaffSession staff = _staff!;
    final String clean = name.trim();
    if (clean.isEmpty) {
      throw const AccountingException('EMPTY_NAME', 'أدخل اسم الخامة.');
    }
    final DisplayUnitDef unitDef = UnitCatalog.byKey(
      displayUnitKey,
      fallbackBaseUnit: baseUnit,
    );
    final DateTime nowUtc = DateTime.now().toUtc();
    final String targetId = existingId ?? _uuid.v4();
    if (existingId == null) {
      await _db.inventoryDao.insertIngredient(
        RawIngredientsCompanion.insert(
          id: targetId,
          tenantId: staff.tenantId,
          branchId: Value<String?>(staff.branchId.isEmpty ? null : staff.branchId),
          name: clean,
          baseUnit: unitDef.baseUnit,
          minThreshold: Value<int>(minThresholdScaled < 0 ? 0 : minThresholdScaled),
          createdAt: Value<DateTime>(nowUtc),
          updatedAt: Value<DateTime>(nowUtc),
        ),
      );
    } else {
      await (_db.update(_db.rawIngredients)..where(
            ($RawIngredientsTable t) =>
                t.tenantId.equals(staff.tenantId) & t.id.equals(existingId),
          ))
          .write(
            RawIngredientsCompanion(
              name: Value<String>(clean),
              minThreshold: Value<int>(minThresholdScaled < 0 ? 0 : minThresholdScaled),
              updatedAt: Value<DateTime>(nowUtc),
            ),
          );
    }
    await DisplayUnitStore.save(_db, staff.tenantId, targetId, unitDef.key);
    await refresh();
  }

  Future<void> purchaseIngredient({
    required String ingredientId,
    required ScaledQty inputQty,
    required String inputUnit,
    required int totalCostPiasters,
    String paymentMethod = 'cash',
    int? packSize,
    String notes = '',
  }) async {
    final StaffSession staff = _staff!;
    final RawIngredientRow? ing = state.findIngredient(ingredientId);
    final bool packOnWeightOrVol =
        ing != null &&
        ing.baseUnit != 'pcs' &&
        packSize != null &&
        packSize > 0 &&
        inputUnit == ing.baseUnit;
    final ScaledQty effectiveQty = packOnWeightOrVol
        ? ScaledQty.fromScaled(inputQty.scaled * packSize)
        : inputQty;
    await ref.read(inventoryBomServiceProvider).purchaseIngredient(
      tenantId: staff.tenantId,
      branchId: staff.branchId.isEmpty ? null : staff.branchId,
      rawIngredientId: ingredientId,
      inputQty: effectiveQty,
      inputUnit: inputUnit,
      totalCostPiasters: totalCostPiasters,
      processedByUserId: staff.userId,
      paymentMethod: paymentMethod,
      packSize: packOnWeightOrVol ? null : packSize,
      notes: notes,
    );
    await refresh();
  }

  Future<void> recordWaste({
    required String ingredientId,
    required ScaledQty inputQty,
    required String inputUnit,
    String notes = '',
  }) async {
    final StaffSession staff = _staff!;
    await ref.read(inventoryBomServiceProvider).recordWaste(
      tenantId: staff.tenantId,
      branchId: staff.branchId.isEmpty ? null : staff.branchId,
      rawIngredientId: ingredientId,
      inputQty: inputQty,
      inputUnit: inputUnit,
      processedByUserId: staff.userId,
      notes: notes,
    );
    await refresh();
  }

  Future<void> adjustStocktake({
    required String ingredientId,
    required ScaledQty countedBaseQty,
    String notes = '',
  }) async {
    final StaffSession staff = _staff!;
    await ref.read(inventoryBomServiceProvider).adjustStocktake(
      tenantId: staff.tenantId,
      branchId: staff.branchId.isEmpty ? null : staff.branchId,
      rawIngredientId: ingredientId,
      countedBaseQty: countedBaseQty,
      processedByUserId: staff.userId,
      notes: notes,
    );
    await refresh();
  }

  Future<List<StockMovementRow>> listMovements(String ingredientId) async {
    final StaffSession? staff = _staff;
    if (staff == null) return const <StockMovementRow>[];
    return _db.inventoryDao.listMovementsForIngredient(
      staff.tenantId,
      ingredientId,
    );
  }

  Future<void> saveRecipe({
    required String menuItemId,
    required List<RecipeLineDraft> lines,
  }) async {
    final StaffSession staff = _staff!;
    final DateTime nowUtc = DateTime.now().toUtc();
    await _db.transaction(() async {
      RecipeRow? recipe = await _db.inventoryDao.getRecipeForMenuItem(
        staff.tenantId,
        menuItemId,
      );
      if (recipe == null) {
        final String recipeId = _uuid.v4();
        await _db.inventoryDao.insertRecipe(
          RecipesCompanion.insert(
            id: recipeId,
            tenantId: staff.tenantId,
            menuItemId: menuItemId,
            createdAt: Value<DateTime>(nowUtc),
            updatedAt: Value<DateTime>(nowUtc),
          ),
        );
        recipe = await _db.inventoryDao.getRecipeForMenuItem(
          staff.tenantId,
          menuItemId,
        );
      }
      final String rId = recipe!.id;
      final List<RecipeItemRow> existing = await (_db.select(
        _db.recipeItems,
      )..where(($RecipeItemsTable t) => t.recipeId.equals(rId))).get();
      final Map<String, RecipeItemRow> byIngredient = <String, RecipeItemRow>{
        for (final RecipeItemRow r in existing) r.rawIngredientId: r,
      };
      final Set<String> keepIngIds = lines
          .where((RecipeLineDraft l) => l.qtyBaseUnitsScaled > 0)
          .map((RecipeLineDraft l) => l.rawIngredientId)
          .toSet();
      for (final RecipeItemRow old in existing) {
        if (!keepIngIds.contains(old.rawIngredientId) && old.deletedAt == null) {
          await (_db.update(_db.recipeItems)..where(($RecipeItemsTable t) => t.id.equals(old.id)))
              .write(
                RecipeItemsCompanion(
                  deletedAt: Value<DateTime>(nowUtc),
                  updatedAt: Value<DateTime>(nowUtc),
                ),
              );
        }
      }
      for (final RecipeLineDraft draft in lines) {
        if (draft.qtyBaseUnitsScaled <= 0) continue;
        final RecipeItemRow? prev = byIngredient[draft.rawIngredientId];
        if (prev != null) {
          await (_db.update(_db.recipeItems)..where(($RecipeItemsTable t) => t.id.equals(prev.id)))
              .write(
                RecipeItemsCompanion(
                  qtyBaseUnits: Value<int>(draft.qtyBaseUnitsScaled),
                  deletedAt: const Value<DateTime?>(null),
                  updatedAt: Value<DateTime>(nowUtc),
                ),
              );
        } else {
          await _db.inventoryDao.insertRecipeItem(
            RecipeItemsCompanion.insert(
              id: _uuid.v4(),
              tenantId: staff.tenantId,
              recipeId: rId,
              rawIngredientId: draft.rawIngredientId,
              qtyBaseUnits: draft.qtyBaseUnitsScaled,
              createdAt: Value<DateTime>(nowUtc),
              updatedAt: Value<DateTime>(nowUtc),
            ),
          );
        }
      }
    });
    await refresh();
  }
}

final NotifierProvider<InventoryBomController, InventoryBomState>
inventoryBomProvider =
    NotifierProvider<InventoryBomController, InventoryBomState>(
      InventoryBomController.new,
    );
