import 'package:classico_pro/core/accounting/scaled_qty.dart';
import 'package:classico_pro/core/catalog/menu_category_catalog.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/inventory/unit_catalog.dart';
import 'package:classico_pro/core/operations/inventory_bom_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/desktop/inventory_bom/desktop_recipe_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Opens a luxury desktop BOM Recipe editor modal for [item].
Future<void> showDesktopRecipeEditorDialog(
  BuildContext context,
  WidgetRef ref,
  MenuItemRow item,
) {
  return showDialog<void>(
    context: context,
    builder: (BuildContext ctx) => _DesktopRecipeEditorDialog(item: item),
  );
}

class _DesktopRecipeEditorDialog extends ConsumerStatefulWidget {
  const _DesktopRecipeEditorDialog({required this.item});
  final MenuItemRow item;

  @override
  ConsumerState<_DesktopRecipeEditorDialog> createState() =>
      _DesktopRecipeEditorDialogState();
}

class _DesktopRecipeEditorDialogState
    extends ConsumerState<_DesktopRecipeEditorDialog> {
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
      final List<RecipeLineDraft> drafts = <RecipeLineDraft>[
        for (final l in _lines)
          RecipeLineDraft(
            rawIngredientId: l.rawIngredientId,
            qtyBaseUnitsScaled: ScaledQty.parse(l.qtyCtrl.text).scaled,
          ),
      ];
      await ref.read(inventoryBomProvider.notifier).saveRecipe(
        menuItemId: widget.item.id,
        lines: drafts,
      );
      if (mounted) {
        ref.read(toastProvider.notifier).success(
          'تم حفظ وصفة «${widget.item.name}» بنجاح.',
          title: 'الوصفات والمخزون',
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
    final List<RawIngredientRow> available = st.ingredients
        .where((ing) => _lines.every((l) => l.rawIngredientId != ing.id))
        .toList(growable: false);

    return AlertDialog(
      titlePadding: const EdgeInsetsDirectional.fromSTEB(24, 20, 24, 12),
      contentPadding: const EdgeInsetsDirectional.fromSTEB(24, 4, 24, 12),
      title: Row(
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
          const SizedBox(width: 12),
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
                  'تُخصم المكوّنات تلقائياً من المخزون عند كل طلب',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: tokens.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 580,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            DesktopRecipeSummaryStrip(
              salePiasters: widget.item.salePricePiasters,
              costPiasters: _previewCost(st),
            ),
            const SizedBox(height: 14),
            Row(
              children: <Widget>[
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: ValueKey<int>(_dropdownKey),
                    isExpanded: true,
                    initialValue: _addIngId,
                    decoration: const InputDecoration(
                      labelText: 'اختر خامة لإضافتها (فتلة ينسون، قرفة، جنزبيل...)',
                      isDense: true,
                    ),
                    items: available.map((RawIngredientRow ing) {
                      final DisplayUnitDef u = UnitCatalog.byKey(
                        st.displayUnitKeyFor(ing),
                        fallbackBaseUnit: ing.baseUnit,
                      );
                      return DropdownMenuItem<String>(
                        value: ing.id,
                        child: Row(
                          children: <Widget>[
                            AppIcons.build(u.icon, size: 15, color: tokens.accent),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                ing.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Text(
                              '(${st.formatQtyFor(ing)})',
                              style: TextStyle(
                                color: ing.currentQty < 0
                                    ? tokens.danger
                                    : tokens.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(growable: false),
                    onChanged: (String? v) => setState(() => _addIngId = v),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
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
                  icon: AppIcons.build(
                    AppIcons.add,
                    size: 16,
                    color: tokens.onAccent,
                  ),
                  label: const Text('إضافة'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: _lines.isEmpty
                  ? Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: tokens.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: tokens.borderSubtle),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          AppIcons.build(
                            AppIcons.flask,
                            size: 28,
                            color: tokens.textSecondary,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'اختر خامات من القائمة بالأعلى لبناء وصفة هذا الصنف.',
                            style: TextStyle(color: tokens.textSecondary),
                          ),
                        ],
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: _lines.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 6),
                      itemBuilder: (BuildContext _, int i) {
                        final line = _lines[i];
                        final RawIngredientRow? ing = st.findIngredient(
                          line.rawIngredientId,
                        );
                        if (ing == null) return const SizedBox.shrink();
                        return DesktopRecipeLineCard(
                          ing: ing,
                          state: st,
                          qtyCtrl: line.qtyCtrl,
                          onChanged: () => setState(() {}),
                          onRemove: () => setState(() {
                            _lines.removeAt(i).qtyCtrl.dispose();
                          }),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          icon: AppIcons.build(AppIcons.check, size: 16, color: tokens.onAccent),
          label: Text(_saving ? 'جاري الحفظ...' : 'حفظ الوصفة'),
        ),
      ],
    );
  }
}
