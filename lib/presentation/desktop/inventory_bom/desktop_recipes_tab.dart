import 'dart:async';

import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/accounting/scaled_qty.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/inventory_bom_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Desktop BOM Recipe editor with live unit cost & profit margin preview.
class DesktopRecipesTab extends ConsumerStatefulWidget {
  const DesktopRecipesTab({super.key, required this.state});
  final InventoryBomState state;

  @override
  ConsumerState<DesktopRecipesTab> createState() => _DesktopRecipesTabState();
}

class _DesktopRecipesTabState extends ConsumerState<DesktopRecipesTab> {
  String? _selectedMenuItemId;
  String? _loadedForMenuItemId;
  final List<({String rawIngredientId, TextEditingController qtyCtrl})> _lines =
      <({String rawIngredientId, TextEditingController qtyCtrl})>[];
  String? _addIngId;
  int _ingDropdownKey = 0;

  @override
  void dispose() {
    for (final l in _lines) {
      l.qtyCtrl.dispose();
    }
    super.dispose();
  }

  void _syncLines(String? menuItemId) {
    if (menuItemId == null || _loadedForMenuItemId == menuItemId) return;
    for (final l in _lines) {
      l.qtyCtrl.dispose();
    }
    _lines.clear();
    _loadedForMenuItemId = menuItemId;
    final List<RecipeItemRow> existing =
        widget.state.recipesByMenuItem[menuItemId] ?? const <RecipeItemRow>[];
    for (final RecipeItemRow r in existing) {
      _lines.add((
        rawIngredientId: r.rawIngredientId,
        qtyCtrl: TextEditingController(
          text: ScaledQty.fromScaled(r.qtyBaseUnits).toDecimal4(),
        ),
      ));
    }
  }

  int _previewCostPiasters() {
    int total = 0;
    for (final l in _lines) {
      final RawIngredientRow? ing = widget.state.findIngredient(l.rawIngredientId);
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
    final String? menuId = _selectedMenuItemId;
    if (menuId == null) return;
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
        menuItemId: menuId,
        lines: drafts,
      );
      if (mounted) {
        ref.read(toastProvider.notifier).success('تم حفظ وصفة الصنف بنجاح.');
      }
    } on Exception catch (e) {
      if (mounted) ref.read(toastProvider.notifier).error('$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    if (_selectedMenuItemId == null && widget.state.menuItems.isNotEmpty) {
      _selectedMenuItemId = widget.state.menuItems.first.id;
    }
    _syncLines(_selectedMenuItemId);
    final MenuItemRow? item = widget.state.menuItems
        .where((MenuItemRow m) => m.id == _selectedMenuItemId)
        .firstOrNull;
    final int estCost = _previewCostPiasters();
    final int sale = item?.salePricePiasters ?? 0;
    final int margin = sale - estCost;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(
          width: 280,
          child: Container(
            decoration: BoxDecoration(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: tokens.borderSubtle),
            ),
            child: ListView.builder(
              itemCount: widget.state.menuItems.length,
              itemBuilder: (BuildContext _, int i) {
                final MenuItemRow m = widget.state.menuItems[i];
                final bool sel = m.id == _selectedMenuItemId;
                return ListTile(
                  selected: sel,
                  selectedTileColor: tokens.accentSoft,
                  dense: true,
                  title: Text(m.name),
                  subtitle: Text(
                    Money.fromPiasters(m.salePricePiasters).formatEgp(),
                  ),
                  onTap: () => setState(() => _selectedMenuItemId = m.id),
                );
              },
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Container(
            padding: const EdgeInsetsDirectional.all(16),
            decoration: BoxDecoration(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: tokens.borderSubtle),
            ),
            child: item == null
                ? const Center(child: Text('أضف أصنافاً أولاً لإعداد الوصفات.'))
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              'وصفة: ${item.name}',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          Text(
                            'التكلفة: ${Money.fromPiasters(estCost).formatEgp()} · الهامش: ${Money.fromPiasters(margin).formatEgp()}',
                            style: AppTypography.tabular(
                              Theme.of(context).textTheme.labelLarge ??
                                  const TextStyle(fontSize: 13),
                            ).copyWith(
                              color: margin >= 0 ? tokens.success : tokens.danger,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              key: ValueKey<int>(_ingDropdownKey),
                              isExpanded: true,
                              initialValue: _addIngId,
                              decoration: const InputDecoration(
                                labelText: 'اختر خامة لإضافتها للوصفة',
                                isDense: true,
                              ),
                              items: widget.state.ingredients
                                  .where(
                                    (RawIngredientRow ing) => _lines.every(
                                      (l) => l.rawIngredientId != ing.id,
                                    ),
                                  )
                                  .map(
                                    (RawIngredientRow ing) =>
                                        DropdownMenuItem<String>(
                                          value: ing.id,
                                          child: Text('${ing.name} (${ing.baseUnit})'),
                                        ),
                                  )
                                  .toList(growable: false),
                              onChanged: (String? v) =>
                                  setState(() => _addIngId = v),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.icon(
                            onPressed: _addIngId == null
                                ? null
                                : () {
                                    setState(() {
                                      _lines.add((
                                        rawIngredientId: _addIngId!,
                                        qtyCtrl: TextEditingController(text: '10'),
                                      ));
                                      _addIngId = null;
                                      _ingDropdownKey++;
                                    });
                                  },
                            icon: AppIcons.build(
                              AppIcons.add,
                              size: 16,
                              color: tokens.onAccent,
                            ),
                            label: const Text('إضافة خامة'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: _lines.isEmpty
                            ? const Center(
                                child: Text('لا توجد خامات مرتبطة بهذا الصنف.'),
                              )
                            : ListView.separated(
                                itemCount: _lines.length,
                                separatorBuilder: (_, _) =>
                                    Divider(color: tokens.borderSubtle),
                                itemBuilder: (BuildContext _, int i) {
                                  final line = _lines[i];
                                  final RawIngredientRow? ing = widget.state
                                      .findIngredient(line.rawIngredientId);
                                  return Row(
                                    children: <Widget>[
                                      Expanded(
                                        child: Text(ing?.name ?? 'خامة محذوفة'),
                                      ),
                                      SizedBox(
                                        width: 140,
                                        child: TextField(
                                          controller: line.qtyCtrl,
                                          onChanged: (_) => setState(() {}),
                                          textDirection: TextDirection.ltr,
                                          keyboardType:
                                              const TextInputType.numberWithOptions(
                                                decimal: true,
                                              ),
                                          decoration: InputDecoration(
                                            isDense: true,
                                            suffixText: ing?.baseUnit ?? '',
                                          ),
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'إزالة',
                                        onPressed: () {
                                          setState(() {
                                            line.qtyCtrl.dispose();
                                            _lines.removeAt(i);
                                          });
                                        },
                                        icon: AppIcons.build(
                                          AppIcons.close,
                                          size: 16,
                                          color: tokens.danger,
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                      ),
                      const SizedBox(height: 10),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: FilledButton.icon(
                          onPressed: () => unawaited(_save()),
                          icon: AppIcons.build(
                            AppIcons.check,
                            size: 16,
                            color: tokens.onAccent,
                          ),
                          label: const Text('حفظ الوصفة (BOM)'),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}
