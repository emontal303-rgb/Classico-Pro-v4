import 'dart:async';

import 'package:classico_pro/core/accounting/scaled_qty.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/inventory/unit_catalog.dart';
import 'package:classico_pro/core/operations/inventory_bom_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/presentation/desktop/common/desktop_data_grid.dart';
import 'package:classico_pro/presentation/desktop/inventory_bom/desktop_ingredient_dialogs.dart';
import 'package:classico_pro/presentation/desktop/inventory_bom/desktop_recipe_editor_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum _StockFilter { all, negative, low }

/// Desktop Raw Ingredients tab with rich display units (`فتلة`/`جرام`/`مل`...),
/// shortage/negative filters, and clickable `مستخدم في:` recipe chips.
class DesktopIngredientsTab extends ConsumerStatefulWidget {
  const DesktopIngredientsTab({super.key, required this.state});
  final InventoryBomState state;

  @override
  ConsumerState<DesktopIngredientsTab> createState() =>
      _DesktopIngredientsTabState();
}

class _DesktopIngredientsTabState extends ConsumerState<DesktopIngredientsTab> {
  final TextEditingController _searchCtrl = TextEditingController();
  _StockFilter _filter = _StockFilter.all;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final InventoryBomState state = widget.state;
    final String q = _searchCtrl.text.trim().toLowerCase();

    final List<RawIngredientRow> filtered = state.ingredients
        .where((RawIngredientRow ing) {
          if (q.isNotEmpty && !ing.name.toLowerCase().contains(q)) return false;
          if (_filter == _StockFilter.negative) return ing.currentQty < 0;
          if (_filter == _StockFilter.low) {
            return state.lowStockIds.contains(ing.id) || ing.currentQty < 0;
          }
          return true;
        })
        .toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            SizedBox(
              width: 240,
              child: TextField(
                controller: _searchCtrl,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'بحث عن خامة...',
                  isDense: true,
                  prefixIcon: Icon(AppIcons.search, size: 18),
                ),
              ),
            ),
            const SizedBox(width: 10),
            _FilterPill(
              label: 'الكل (${state.ingredients.length})',
              selected: _filter == _StockFilter.all,
              color: tokens.accent,
              onTap: () => setState(() => _filter = _StockFilter.all),
            ),
            const SizedBox(width: 6),
            _FilterPill(
              label: 'أرصدة سالبة (${state.negativeStockIds.length})',
              selected: _filter == _StockFilter.negative,
              color: tokens.danger,
              onTap: () => setState(() => _filter = _StockFilter.negative),
            ),
            const SizedBox(width: 6),
            _FilterPill(
              label: 'نواقص (${state.lowStockIds.length})',
              selected: _filter == _StockFilter.low,
              color: tokens.warning,
              onTap: () => setState(() => _filter = _StockFilter.low),
            ),
            const Spacer(),
            FilledButton.icon(
              onPressed: () => unawaited(
                showDesktopIngredientEditorDialog(context, ref),
              ),
              icon: AppIcons.build(
                AppIcons.add,
                size: 16,
                color: tokens.onAccent,
              ),
              label: const Text('إضافة خامة'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: tokens.borderSubtle),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: DesktopDataGrid(
                minWidth: 820,
                columns: const <DesktopGridColumn>[
                  DesktopGridColumn(label: 'الخامة', flex: 2),
                  DesktopGridColumn(label: 'الرصيد الحالي', flex: 2),
                  DesktopGridColumn(label: 'حد التنبيه', flex: 1),
                  DesktopGridColumn(label: 'متوسط التكلفة (WAC)', flex: 2),
                  DesktopGridColumn(label: 'مستخدم في', flex: 3),
                  DesktopGridColumn(label: 'إجراءات', fixedWidth: 220),
                ],
                rows: filtered
                    .map((RawIngredientRow ing) {
                      final bool neg = ing.currentQty < 0;
                      final bool low = state.lowStockIds.contains(ing.id);
                      final String unitKey = state.displayUnitKeyFor(ing);
                      final DisplayUnitDef u = UnitCatalog.byKey(
                        unitKey,
                        fallbackBaseUnit: ing.baseUnit,
                      );
                      final List<MenuItemRow> usedIn = state.usedInMenuItems(
                        ing.id,
                      );
                      return DesktopGridRow(
                        key: ValueKey<String>(ing.id),
                        cells: <Widget>[
                          Row(
                            children: <Widget>[
                              Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: (neg
                                          ? tokens.danger
                                          : (low
                                                ? tokens.warning
                                                : tokens.accent))
                                      .withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Center(
                                  child: AppIcons.build(
                                    u.icon,
                                    size: 15,
                                    color: neg
                                        ? tokens.danger
                                        : (low
                                              ? tokens.warning
                                              : tokens.accent),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  ing.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Row(
                            children: <Widget>[
                              Directionality(
                                textDirection: TextDirection.ltr,
                                child: Text(
                                  UnitCatalog.formatQty(ing.currentQty),
                                  style: AppTypography.tabular(
                                    Theme.of(context).textTheme.bodyMedium ??
                                        const TextStyle(fontSize: 13),
                                  ).copyWith(
                                    color: neg
                                        ? tokens.danger
                                        : (low
                                              ? tokens.warning
                                              : tokens.textPrimary),
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                u.label,
                                style: TextStyle(
                                  color: tokens.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                              if (neg || low) ...<Widget>[
                                const SizedBox(width: 6),
                                AppIcons.build(
                                  AppIcons.warning,
                                  size: 14,
                                  color: neg ? tokens.danger : tokens.warning,
                                ),
                              ],
                            ],
                          ),
                          Text(
                            '${UnitCatalog.formatQty(ing.minThreshold)} ${u.label}',
                            style: TextStyle(color: tokens.textSecondary),
                          ),
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              '${(ing.wacCostPiastersPerUnit / (ScaledQty.scale * 100)).toStringAsFixed(2)} ج / ${u.label}',
                              style: AppTypography.tabular(
                                const TextStyle(fontSize: 12.5),
                              ),
                            ),
                          ),
                          usedIn.isEmpty
                              ? Text(
                                  'غير مرتبط بوصفة بعد',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: tokens.textSecondary,
                                  ),
                                )
                              : Wrap(
                                  spacing: 4,
                                  runSpacing: 4,
                                  children: usedIn.take(3).map((MenuItemRow m) {
                                    return InkWell(
                                      borderRadius: BorderRadius.circular(6),
                                      onTap: () => unawaited(
                                        showDesktopRecipeEditorDialog(
                                          context,
                                          ref,
                                          m,
                                        ),
                                      ),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: tokens.accentSoft,
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          m.name,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: tokens.accent,
                                          ),
                                        ),
                                      ),
                                    );
                                  }).toList(growable: false),
                                ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              IconButton(
                                tooltip: 'شراء (مفرد أو علبة)',
                                visualDensity: VisualDensity.compact,
                                onPressed: () => unawaited(showDesktopStockActionDialog(context, ref, ing, 'purchase')),
                                icon: AppIcons.build(AppIcons.add, size: 16, color: tokens.success),
                              ),
                              IconButton(
                                tooltip: 'هالك',
                                visualDensity: VisualDensity.compact,
                                onPressed: () => unawaited(showDesktopStockActionDialog(context, ref, ing, 'waste')),
                                icon: AppIcons.build(AppIcons.warning, size: 16, color: tokens.danger),
                              ),
                              IconButton(
                                tooltip: 'جرد',
                                visualDensity: VisualDensity.compact,
                                onPressed: () => unawaited(showDesktopStockActionDialog(context, ref, ing, 'stocktake')),
                                icon: AppIcons.build(AppIcons.scale, size: 16, color: tokens.info),
                              ),
                              IconButton(
                                tooltip: 'السجل',
                                visualDensity: VisualDensity.compact,
                                onPressed: () => unawaited(showDesktopStockHistoryDialog(context, ref, ing)),
                                icon: AppIcons.build(AppIcons.history, size: 16, color: tokens.textSecondary),
                              ),
                              IconButton(
                                tooltip: 'تعديل',
                                visualDensity: VisualDensity.compact,
                                onPressed: () => unawaited(showDesktopIngredientEditorDialog(context, ref, existing: ing)),
                                icon: AppIcons.build(AppIcons.edit, size: 16, color: tokens.accent),
                              ),
                            ],
                          ),
                        ],
                      );
                    })
                    .toList(growable: false),
                emptyChild: const Center(child: Text('لا توجد خامات مطابقة.')),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.16) : tokens.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? color.withValues(alpha: 0.7) : tokens.borderSubtle,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
            color: selected ? color : tokens.textSecondary,
          ),
        ),
      ),
    );
  }
}
