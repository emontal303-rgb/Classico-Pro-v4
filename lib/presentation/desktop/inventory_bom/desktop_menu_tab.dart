import 'dart:async';

import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/accounting/money_input_formatter.dart';
import 'package:classico_pro/core/catalog/menu_category_catalog.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/inventory_bom_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/queued_dialog_service.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/desktop/common/desktop_data_grid.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Desktop Menu Items tab: instant search, 15 smart category icon mappings,
/// multi-select checkboxes + bulk soft-delete, add/edit w/ direct stock option.
class DesktopMenuTab extends ConsumerStatefulWidget {
  const DesktopMenuTab({super.key, required this.state});
  final InventoryBomState state;

  @override
  ConsumerState<DesktopMenuTab> createState() => _DesktopMenuTabState();
}

class _DesktopMenuTabState extends ConsumerState<DesktopMenuTab> {
  final TextEditingController _searchCtrl = TextEditingController();
  final Set<String> _selectedIds = <String>{};

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _showItemEditor({MenuItemRow? existing}) async {
    final TextEditingController nameCtrl = TextEditingController(
      text: existing?.name ?? '',
    );
    final TextEditingController priceCtrl = TextEditingController(
      text: existing == null
          ? ''
          : Money.fromPiasters(
              existing.salePricePiasters,
            ).formatEgp(withCurrency: false),
    );
    String categoryKey = existing?.categoryKey ?? 'auto';
    bool isDirect = existing?.isDirectStock ?? false;
    String? directIngId = existing?.directIngredientId;

    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext _, StateSetter setLocal) => AlertDialog(
          title: Text(existing == null ? 'إضافة صنف جديد' : 'تعديل صنف'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'اسم الصنف'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: priceCtrl,
                    textDirection: TextDirection.ltr,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: const <MoneyTextInputFormatter>[
                      MoneyTextInputFormatter(),
                    ],
                    decoration: const InputDecoration(labelText: 'سعر البيع (ج)'),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'التصنيف الذكي',
                    style: Theme.of(ctx).textTheme.labelMedium?.copyWith(
                      color: AppTokens.of(ctx).textSecondary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: categoryKey,
                    menuMaxHeight: 360,
                    decoration: const InputDecoration(
                      contentPadding: EdgeInsetsDirectional.symmetric(horizontal: 12, vertical: 8),
                    ),
                    items: <DropdownMenuItem<String>>[
                      DropdownMenuItem<String>(
                        value: 'auto',
                        child: _CategoryOptionRow(
                          icon: AppIcons.palette,
                          label: 'تلقائي حسب الاسم',
                          color: AppTokens.of(ctx).isDark ? AppTokens.of(ctx).accent : AppTokens.of(ctx).accentStrong,
                        ),
                      ),
                      ...MenuCategoryCatalog.categories.map(
                        (MenuCategoryDef c) => DropdownMenuItem<String>(
                          value: c.key,
                          child: _CategoryOptionRow(
                            icon: c.icon,
                            label: c.label,
                            color: MenuCategoryCatalog.accentColor(AppTokens.of(ctx), c.key),
                          ),
                        ),
                      ),
                      DropdownMenuItem<String>(
                        value: 'other',
                        child: _CategoryOptionRow(
                          icon: AppIcons.tag,
                          label: 'أخرى',
                          color: AppTokens.of(ctx).textSecondary,
                        ),
                      ),
                    ],
                    onChanged: (String? v) {
                      if (v != null) setLocal(() => categoryKey = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  CheckboxListTile(
                    value: isDirect,
                    dense: true,
                    contentPadding: EdgeInsetsDirectional.zero,
                    title: const Text('سحب مباشر من خامة (كانز/مياه)'),
                    onChanged: (bool? v) => setLocal(() => isDirect = v ?? false),
                  ),
                  if (isDirect)
                    DropdownButtonFormField<String?>(
                      initialValue: directIngId,
                      decoration: const InputDecoration(labelText: 'الخامة المرتبطة'),
                      items: widget.state.ingredients
                          .map(
                            (RawIngredientRow i) => DropdownMenuItem<String?>(
                              value: i.id,
                              child: Text('${i.name} (${i.baseUnit})'),
                            ),
                          )
                          .toList(growable: false),
                      onChanged: (String? v) => setLocal(() => directIngId = v),
                    ),
                ],
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  final int price = Money.parseEgp(priceCtrl.text).piasters;
                  await ref.read(inventoryBomProvider.notifier).saveMenuItem(
                    existingId: existing?.id,
                    name: nameCtrl.text,
                    salePricePiasters: price,
                    categoryKey: categoryKey,
                    isDirectStock: isDirect,
                    directIngredientId: directIngId,
                  );
                  if (ctx.mounted) Navigator.of(ctx).pop();
                } on Exception catch (e) {
                  ref.read(toastProvider.notifier).error('$e');
                }
              },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
    priceCtrl.dispose();
  }

  Future<void> _bulkDelete() async {
    if (_selectedIds.isEmpty) return;
    final bool ok = await ref.read(queuedDialogProvider.notifier).showConfirm(
      title: 'حذف الأصناف المختارة',
      message: 'هل تريد إخفاء/حذف ${_selectedIds.length} صنفاً من القائمة؟',
      tone: DialogTone.danger,
      confirmLabel: 'حذف المختار',
    );
    if (!ok || !mounted) return;
    await ref.read(inventoryBomProvider.notifier).bulkDeleteMenuItems(_selectedIds);
    setState(_selectedIds.clear);
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final String q = _searchCtrl.text.trim().toLowerCase();
    final List<MenuItemRow> filtered = widget.state.menuItems
        .where(
          (MenuItemRow m) =>
              q.isEmpty ||
              m.name.toLowerCase().contains(q) ||
              MenuCategoryCatalog.byKey(m.categoryKey)
                  .label
                  .toLowerCase()
                  .contains(q),
        )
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
              width: 280,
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
              onPressed: () => unawaited(_showItemEditor()),
              icon: AppIcons.build(AppIcons.add, size: 16, color: tokens.onAccent),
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
                  DesktopGridColumn(label: '', fixedWidth: 54),
                ],
                rows: filtered
                    .map((MenuItemRow m) {
                      final MenuCategoryDef cat =
                          MenuCategoryCatalog.byKey(m.categoryKey);
                      final Color catColor = MenuCategoryCatalog.accentColor(
                        tokens,
                        m.categoryKey,
                      );
                      final int cost = widget.state.unitCostsPiasters[m.id] ?? 0;
                      final int margin = m.salePricePiasters - cost;
                      final String marginPct = m.salePricePiasters > 0
                          ? '${((margin / m.salePricePiasters) * 100).round()}%'
                          : '—';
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
                                  style: const TextStyle(fontWeight: FontWeight.w700),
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
                              : const Text('بدون وصفة'),
                          IconButton(
                            tooltip: 'تعديل',
                            visualDensity: VisualDensity.compact,
                            onPressed: () =>
                                unawaited(_showItemEditor(existing: m)),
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

class _CategoryOptionRow extends StatelessWidget {
  const _CategoryOptionRow({required this.icon, required this.label, required this.color});
  final AppIcon icon;
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(color: color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(8)),
        child: Center(child: AppIcons.build(icon, size: 16, color: color)),
      ),
      const SizedBox(width: 10),
      Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
    ],
  );
}
