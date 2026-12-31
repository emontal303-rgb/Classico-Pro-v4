import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/accounting/scaled_qty.dart';
import 'package:classico_pro/core/catalog/menu_category_catalog.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/inventory/unit_catalog.dart';
import 'package:classico_pro/core/operations/inventory_bom_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Opens a touch-friendly Mobile BOM Recipe editor bottom sheet for [item].
Future<void> showMobileRecipeEditorSheet(
  BuildContext context,
  WidgetRef ref,
  MenuItemRow item,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext ctx) => _MobileRecipeEditorSheet(item: item),
  );
}

class _MobileRecipeEditorSheet extends ConsumerStatefulWidget {
  const _MobileRecipeEditorSheet({required this.item});
  final MenuItemRow item;

  @override
  ConsumerState<_MobileRecipeEditorSheet> createState() =>
      _MobileRecipeEditorSheetState();
}

class _MobileRecipeEditorSheetState
    extends ConsumerState<_MobileRecipeEditorSheet> {
  final List<({String rawIngredientId, TextEditingController qtyCtrl})> _lines =
      <({String rawIngredientId, TextEditingController qtyCtrl})>[];
  String? _addIngId;
  int _dropdownKey = 0;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final InventoryBomState st = ref.read(inventoryBomProvider);
    final List<RecipeItemRow> existing =
        st.recipesByMenuItem[widget.item.id] ?? const <RecipeItemRow>[];
    for (final RecipeItemRow r in existing) {
      _lines.add((
        rawIngredientId: r.rawIngredientId,
        qtyCtrl: TextEditingController(
          text: UnitCatalog.formatQty(r.qtyBaseUnits).replaceAll(',', ''),
        ),
      ));
    }
  }

  @override
  void dispose() {
    for (final l in _lines) {
      l.qtyCtrl.dispose();
    }
    super.dispose();
  }

  int _previewCost(InventoryBomState st) {
    int total = 0;
    for (final l in _lines) {
      final RawIngredientRow? ing = st.findIngredient(l.rawIngredientId);
      if (ing == null) continue;
      try {
        final ScaledQty q = ScaledQty.parse(l.qtyCtrl.text);
        total += ScaledQty.computeTotalCostPiasters(
          qtyScaled: q.scaled,
          unitCostPiastersScaled: ing.wacCostPiastersPerUnit,
        );
      } on Exception {
        continue;
      }
    }
    return total;
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final List<RecipeLineDraft> drafts = <RecipeLineDraft>[];
      for (final l in _lines) {
        final ScaledQty q = ScaledQty.parse(l.qtyCtrl.text);
        drafts.add(
          RecipeLineDraft(
            rawIngredientId: l.rawIngredientId,
            qtyBaseUnitsScaled: q.scaled,
          ),
        );
      }
      await ref.read(inventoryBomProvider.notifier).saveRecipe(
        menuItemId: widget.item.id,
        lines: drafts,
      );
      if (mounted) {
        ref.read(toastProvider.notifier).success(
          'تم حفظ وصفة «${widget.item.name}».',
        );
        Navigator.of(context).pop();
      }
    } on Exception catch (e) {
      if (mounted) ref.read(toastProvider.notifier).error('$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final InventoryBomState st = ref.watch(inventoryBomProvider);
    final MenuCategoryDef cat = MenuCategoryCatalog.byKey(
      widget.item.categoryKey,
    );
    final Color catColor = MenuCategoryCatalog.accentColor(
      tokens,
      widget.item.categoryKey,
    );
    final int cost = _previewCost(st);
    final int profit = widget.item.salePricePiasters - cost;
    final List<RawIngredientRow> available = st.ingredients
        .where(
          (RawIngredientRow ing) =>
              _lines.every((l) => l.rawIngredientId != ing.id),
        )
        .toList(growable: false);

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsetsDirectional.fromSTEB(
          16,
          12,
          16,
          16 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: catColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Center(
                    child: AppIcons.build(cat.icon, size: 20, color: catColor),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'وصفة: ${widget.item.name}',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'التكلفة: ${Money.fromPiasters(cost).formatEgp()} · الربح: ${Money.fromPiasters(profit).formatEgp()}',
                        style: AppTypography.tabular(
                          TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: profit >= 0 ? tokens.success : tokens.danger,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: ValueKey<int>(_dropdownKey),
                    isExpanded: true,
                    initialValue: _addIngId,
                    decoration: const InputDecoration(
                      labelText: 'أضف خامة',
                      isDense: true,
                    ),
                    items: available
                        .map(
                          (RawIngredientRow ing) => DropdownMenuItem<String>(
                            value: ing.id,
                            child: Text(
                              '${ing.name} (${st.unitLabelFor(ing)})',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(growable: false),
                    onChanged: (String? v) => setState(() => _addIngId = v),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 48,
                  child: FilledButton(
                    onPressed: _addIngId == null
                        ? null
                        : () {
                            final RawIngredientRow? picked = st.findIngredient(
                              _addIngId!,
                            );
                            final String defQty = picked == null
                                ? '1'
                                : UnitCatalog.byKey(
                                    st.displayUnitKeyFor(picked),
                                    fallbackBaseUnit: picked.baseUnit,
                                  ).defaultRecipeQty;
                            setState(() {
                              _lines.add((
                                rawIngredientId: _addIngId!,
                                qtyCtrl: TextEditingController(text: defQty),
                              ));
                              _addIngId = null;
                              _dropdownKey++;
                            });
                          },
                    child: const Text('إضافة'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_lines.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: Text(
                    'لا توجد خامات مرتبطة بهذا الصنف بعد.',
                    style: TextStyle(color: tokens.textSecondary),
                  ),
                ),
              )
            else
              ...List<Widget>.generate(_lines.length, (int i) {
                final line = _lines[i];
                final RawIngredientRow? ing = st.findIngredient(
                  line.rawIngredientId,
                );
                if (ing == null) return const SizedBox.shrink();
                final DisplayUnitDef u = UnitCatalog.byKey(
                  st.displayUnitKeyFor(ing),
                  fallbackBaseUnit: ing.baseUnit,
                );
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsetsDirectional.fromSTEB(10, 8, 6, 8),
                  decoration: BoxDecoration(
                    color: tokens.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: tokens.borderSubtle),
                  ),
                  child: Row(
                    children: <Widget>[
                      AppIcons.build(u.icon, size: 17, color: tokens.accent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          ing.name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      SizedBox(
                        width: 72,
                        child: TextField(
                          controller: line.qtyCtrl,
                          textDirection: TextDirection.ltr,
                          textAlign: TextAlign.center,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 8,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        u.label,
                        style: TextStyle(
                          fontSize: 12,
                          color: tokens.textSecondary,
                        ),
                      ),
                      IconButton(
                        onPressed: () => setState(() {
                          _lines.removeAt(i).qtyCtrl.dispose();
                        }),
                        icon: AppIcons.build(
                          AppIcons.delete,
                          size: 18,
                          color: tokens.danger,
                        ),
                      ),
                    ],
                  ),
                );
              }),
            const SizedBox(height: 12),
            SizedBox(
              height: 48,
              child: FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: AppIcons.build(
                  AppIcons.check,
                  size: 18,
                  color: tokens.onAccent,
                ),
                label: Text(_saving ? 'جاري الحفظ...' : 'حفظ الوصفة'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
