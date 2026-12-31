import 'dart:async';

import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/inventory/unit_catalog.dart';
import 'package:classico_pro/core/operations/inventory_bom_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/presentation/mobile/inventory_bom/mobile_ingredient_sheets.dart';
import 'package:classico_pro/presentation/mobile/inventory_bom/mobile_recipe_editor_sheet.dart';
import 'package:classico_pro/presentation/mobile/theme/mobile_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum _MobileStockFilter { all, negative, low }

/// Mobile Raw Ingredients tab with rich Arabic units (`فتلة`/`جرام`/`مل`...),
/// negative/low-stock filter chips, and `مستخدم في:` quick recipe links.
class MobileIngredientsTab extends ConsumerStatefulWidget {
  const MobileIngredientsTab({super.key, required this.state});
  final InventoryBomState state;

  @override
  ConsumerState<MobileIngredientsTab> createState() =>
      _MobileIngredientsTabState();
}

class _MobileIngredientsTabState extends ConsumerState<MobileIngredientsTab> {
  _MobileStockFilter _filter = _MobileStockFilter.all;
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final MobileDesignSystem ms = MobileDesignSystem.of(context);
    final InventoryBomState state = widget.state;

    final List<RawIngredientRow> filtered = state.ingredients
        .where((RawIngredientRow ing) {
          if (_search.isNotEmpty &&
              !ing.name.toLowerCase().contains(_search)) {
            return false;
          }
          if (_filter == _MobileStockFilter.negative) {
            return ing.currentQty < 0;
          }
          if (_filter == _MobileStockFilter.low) {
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
            Expanded(
              child: TextField(
                onChanged: (String v) =>
                    setState(() => _search = v.trim().toLowerCase()),
                decoration: const InputDecoration(
                  hintText: 'بحث عن خامة...',
                  isDense: true,
                  prefixIcon: Icon(AppIcons.search, size: 18),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: ms.minTouchTarget,
              child: FilledButton.icon(
                onPressed: () => unawaited(
                  showMobileIngredientEditorSheet(context, ref),
                ),
                icon: AppIcons.build(
                  AppIcons.add,
                  size: 18,
                  color: tokens.onAccent,
                ),
                label: const Text('خامة'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            _MobileFilterChip(
              label: 'الكل (${state.ingredients.length})',
              selected: _filter == _MobileStockFilter.all,
              color: tokens.accent,
              onTap: () => setState(() => _filter = _MobileStockFilter.all),
            ),
            const SizedBox(width: 6),
            _MobileFilterChip(
              label: 'سالبة (${state.negativeStockIds.length})',
              selected: _filter == _MobileStockFilter.negative,
              color: tokens.danger,
              onTap: () =>
                  setState(() => _filter = _MobileStockFilter.negative),
            ),
            const SizedBox(width: 6),
            _MobileFilterChip(
              label: 'نواقص (${state.lowStockIds.length})',
              selected: _filter == _MobileStockFilter.low,
              color: tokens.warning,
              onTap: () => setState(() => _filter = _MobileStockFilter.low),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: filtered.isEmpty
              ? const Center(child: Text('لا توجد خامات مطابقة.'))
              : ListView.separated(
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (BuildContext _, int i) {
                    final RawIngredientRow ing = filtered[i];
                    final bool neg = ing.currentQty < 0;
                    final bool low = state.lowStockIds.contains(ing.id);
                    final DisplayUnitDef u = UnitCatalog.byKey(
                      state.displayUnitKeyFor(ing),
                      fallbackBaseUnit: ing.baseUnit,
                    );
                    final List<MenuItemRow> usedIn = state.usedInMenuItems(
                      ing.id,
                    );
                    final Color statusColor = neg
                        ? tokens.danger
                        : (low ? tokens.warning : tokens.accent);

                    return Container(
                      padding: EdgeInsetsDirectional.all(ms.cardPadding - 2),
                      decoration: BoxDecoration(
                        color: tokens.surface,
                        borderRadius: BorderRadius.circular(ms.cardRadius),
                        border: Border.all(
                          color: neg
                              ? tokens.danger
                              : (low ? tokens.warning : tokens.borderSubtle),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: statusColor.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Center(
                                  child: AppIcons.build(
                                    u.icon,
                                    size: 16,
                                    color: statusColor,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  ing.name,
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                              ),
                              Directionality(
                                textDirection: TextDirection.ltr,
                                child: Text(
                                  '${UnitCatalog.formatQty(ing.currentQty)} ${u.label}',
                                  style: TextStyle(
                                    color: statusColor,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (usedIn.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 4,
                              runSpacing: 4,
                              children: usedIn.take(3).map((MenuItemRow m) {
                                return InkWell(
                                  borderRadius: BorderRadius.circular(6),
                                  onTap: () => unawaited(
                                    showMobileRecipeEditorSheet(
                                      context,
                                      ref,
                                      m,
                                    ),
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: tokens.accentSoft,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      'مستخدم في: ${m.name}',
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
                          ],
                          const SizedBox(height: 10),
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => unawaited(
                                    showMobileStockActionSheet(
                                      context,
                                      ref,
                                      ing,
                                      'purchase',
                                    ),
                                  ),
                                  child: const Text('شراء'),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => unawaited(
                                    showMobileStockActionSheet(
                                      context,
                                      ref,
                                      ing,
                                      'waste',
                                    ),
                                  ),
                                  child: const Text('هالك'),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => unawaited(
                                    showMobileStockActionSheet(
                                      context,
                                      ref,
                                      ing,
                                      'stocktake',
                                    ),
                                  ),
                                  child: const Text('جرد'),
                                ),
                              ),
                              const SizedBox(width: 4),
                              IconButton(
                                tooltip: 'تعديل',
                                onPressed: () => unawaited(
                                  showMobileIngredientEditorSheet(
                                    context,
                                    ref,
                                    existing: ing,
                                  ),
                                ),
                                icon: AppIcons.build(
                                  AppIcons.edit,
                                  size: 18,
                                  color: tokens.accent,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _MobileFilterChip extends StatelessWidget {
  const _MobileFilterChip({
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
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? color.withValues(alpha: 0.16) : tokens.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected
                  ? color.withValues(alpha: 0.7)
                  : tokens.borderSubtle,
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? color : tokens.textSecondary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
