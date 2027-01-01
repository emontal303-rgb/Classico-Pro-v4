import 'dart:async';

import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/catalog/menu_category_catalog.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/inventory_bom_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/queued_dialog_service.dart';
import 'package:classico_pro/presentation/desktop/common/desktop_data_grid.dart';
import 'package:classico_pro/presentation/desktop/inventory_bom/desktop_menu_item_dialog.dart';
import 'package:classico_pro/presentation/desktop/inventory_bom/desktop_recipe_editor_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Desktop Menu Items tab: instant search, smart category icons, direct recipe
/// editor button per item, multi-select checkboxes + bulk soft-delete.
class DesktopMenuTab extends ConsumerStatefulWidget {
  const DesktopMenuTab({super.key, required this.state});
  final InventoryBomState state;

  @override
  ConsumerState<DesktopMenuTab> createState() => _DesktopMenuTabState();
}

class _DesktopMenuTabState extends ConsumerState<DesktopMenuTab> {
  final TextEditingController _searchCtrl = TextEditingController();
  final Set<String> _selectedIds = <String>{};
  bool _onlyWithRecipes = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openEditor({MenuItemRow? existing}) => showDesktopMenuItemDialog(
    context: context,
    ref: ref,
    state: widget.state,
    existing: existing,
  );

  Future<void> _bulkDelete() async {
    if (_selectedIds.isEmpty) return;
    final bool ok = await ref.read(queuedDialogProvider.notifier).showConfirm(
      title: 'حذف الأصناف المختارة',
      message: 'هل تريد إخفاء/حذف ${_selectedIds.length} صنفاً من القائمة؟',
      tone: DialogTone.danger,
      confirmLabel: 'حذف المختار',
    );
    if (!ok || !mounted) return;
    await ref
        .read(inventoryBomProvider.notifier)
        .bulkDeleteMenuItems(_selectedIds);
    setState(_selectedIds.clear);
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final String q = _searchCtrl.text.trim().toLowerCase();
    final int withRecipesCount = widget.state.menuItems
        .where(
          (MenuItemRow m) =>
              widget.state.recipesByMenuItem[m.id]?.isNotEmpty ?? false,
        )
        .length;
    final List<MenuItemRow> filtered = widget.state.menuItems
        .where((MenuItemRow m) {
          if (_onlyWithRecipes &&
              !(widget.state.recipesByMenuItem[m.id]?.isNotEmpty ?? false)) {
            return false;
          }
          return q.isEmpty ||
              m.name.toLowerCase().contains(q) ||
              MenuCategoryCatalog.byKey(
                m.categoryKey,
              ).label.toLowerCase().contains(q);
        })
        .toList(growable: false);
    final bool allSelected =
        filtered.isNotEmpty &&
        filtered.every((MenuItemRow m) => _selectedIds.contains(m.id));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            SizedBox(
              width: 300,
              child: TextField(
                controller: _searchCtrl,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'بحث عن صنف أو فئة...',
                  isDense: true,
                  prefixIcon: Icon(AppIcons.search, size: 18),
                ),
              ),
            ),
            const SizedBox(width: 10),
            FilterChip(
              selected: _onlyWithRecipes,
              showCheckmark: false,
              avatar: AppIcons.build(
                AppIcons.flask,
                size: 16,
                color: _onlyWithRecipes
                    ? (tokens.isDark ? tokens.accent : tokens.accentStrong)
                    : tokens.textSecondary,
              ),
              label: Text(
                'الوصفات ($withRecipesCount)',
                style: AppTypography.tabular(
                  TextStyle(
                    fontWeight: FontWeight.w700,
                    color: _onlyWithRecipes
                        ? (tokens.isDark ? tokens.accent : tokens.accentStrong)
                        : tokens.textPrimary,
                  ),
                ),
              ),
              selectedColor: tokens.accentSoft,
              backgroundColor: tokens.surface,
              side: BorderSide(
                color: _onlyWithRecipes ? tokens.accent : tokens.borderSubtle,
              ),
              onSelected: (bool v) => setState(() => _onlyWithRecipes = v),
            ),
            const Spacer(),
            if (_selectedIds.isNotEmpty) ...<Widget>[
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: tokens.danger,
                  foregroundColor: Theme.of(context).colorScheme.onError,
                ),
                onPressed: () => unawaited(_bulkDelete()),
                icon: AppIcons.build(
                  AppIcons.delete,
                  size: 16,
                  color: Theme.of(context).colorScheme.onError,
                ),
                label: Text('حذف المختار (${_selectedIds.length})'),
              ),
              const SizedBox(width: 8),
            ],
            FilledButton.icon(
              onPressed: () => unawaited(_openEditor()),
              icon: AppIcons.build(
                AppIcons.add,
                size: 16,
                color: tokens.onAccent,
              ),
              label: const Text('إضافة صنف'),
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
                showCheckboxes: true,
                allSelected: allSelected,
                onToggleSelectAll: (bool checked) {
                  setState(() {
                    if (checked) {
                      _selectedIds.addAll(filtered.map((m) => m.id));
                    } else {
                      _selectedIds.clear();
                    }
                  });
                },
                columns: const <DesktopGridColumn>[
                  DesktopGridColumn(label: 'الصنف', flex: 3),
                  DesktopGridColumn(label: 'الفئة', flex: 2),
                  DesktopGridColumn(label: 'سعر البيع', flex: 1),
                  DesktopGridColumn(label: 'التكلفة / الهامش', flex: 2),
                  DesktopGridColumn(label: 'الوصفة', fixedWidth: 146),
                  DesktopGridColumn(label: '', fixedWidth: 50),
                ],
                rows: filtered
                    .map((MenuItemRow m) {
                      final MenuCategoryDef cat = MenuCategoryCatalog.byKey(
                        m.categoryKey,
                      );
                      final Color catColor = MenuCategoryCatalog.accentColor(
                        tokens,
                        m.categoryKey,
                      );
                      final int cost = widget.state.unitCostsPiasters[m.id] ?? 0;
                      final int margin = m.salePricePiasters - cost;
                      final String marginPct = m.salePricePiasters > 0
                          ? '${((margin / m.salePricePiasters) * 100).round()}%'
                          : '—';
                      final int lineCount =
                          widget.state.recipesByMenuItem[m.id]?.length ?? 0;
                      return DesktopGridRow(
                        key: ValueKey<String>(m.id),
                        selected: _selectedIds.contains(m.id),
                        backgroundColor: _selectedIds.contains(m.id)
                            ? tokens.infoSoft
                            : tokens.surface,
                        onToggleSelect: (bool checked) {
                          setState(() {
                            if (checked) {
                              _selectedIds.add(m.id);
                            } else {
                              _selectedIds.remove(m.id);
                            }
                          });
                        },
                        cells: <Widget>[
                          Row(
                            children: <Widget>[
                              AppIcons.build(cat.icon, size: 18, color: catColor),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  m.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Text(cat.label),
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              Money.fromPiasters(m.salePricePiasters).formatEgp(),
                              style: AppTypography.tabular(
                                Theme.of(context).textTheme.bodyMedium ??
                                    const TextStyle(fontSize: 13),
                              ),
                            ),
                          ),
                          cost > 0
                              ? Directionality(
                                  textDirection: TextDirection.ltr,
                                  child: Text(
                                    '${Money.fromPiasters(cost).formatEgp(withCurrency: false)} ($marginPct)',
                                    style: TextStyle(
                                      color: margin >= 0
                                          ? tokens.success
                                          : tokens.danger,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                )
                              : const Text('—'),
                          m.isDirectStock
                              ? Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: tokens.infoSoft,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      AppIcons.build(
                                        AppIcons.packageBox,
                                        size: 13,
                                        color: tokens.info,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'سحب مباشر',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: tokens.info,
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    side: BorderSide(
                                      color: lineCount > 0
                                          ? tokens.accent.withValues(alpha: 0.5)
                                          : tokens.borderSubtle,
                                    ),
                                  ),
                                  onPressed: () => unawaited(
                                    showDesktopRecipeEditorDialog(
                                      context,
                                      ref,
                                      m,
                                    ),
                                  ),
                                  icon: AppIcons.build(
                                    AppIcons.flask,
                                    size: 13,
                                    color: lineCount > 0
                                        ? tokens.accent
                                        : tokens.textSecondary,
                                  ),
                                  label: Text(
                                    lineCount > 0
                                        ? '$lineCount مكوّنات'
                                        : 'إعداد وصفة',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: lineCount > 0
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ),
                          IconButton(
                            tooltip: 'تعديل',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => unawaited(_openEditor(existing: m)),
                            icon: AppIcons.build(
                              AppIcons.edit,
                              size: 16,
                              color: tokens.accent,
                            ),
                          ),
                        ],
                      );
                    })
                    .toList(growable: false),
                emptyChild: const Center(child: Text('لا توجد أصناف مطابقة.')),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
