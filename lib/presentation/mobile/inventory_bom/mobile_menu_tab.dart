import 'dart:async';

import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/accounting/money_input_formatter.dart';
import 'package:classico_pro/core/catalog/menu_category_catalog.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/inventory_bom_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/ui_services/queued_dialog_service.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/mobile/inventory_bom/mobile_recipe_editor_sheet.dart';
import 'package:classico_pro/presentation/mobile/theme/mobile_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MobileMenuTab extends ConsumerStatefulWidget {
  const MobileMenuTab({super.key, required this.state});
  final InventoryBomState state;

  @override
  ConsumerState<MobileMenuTab> createState() => _MobileMenuTabState();
}

class _MobileMenuTabState extends ConsumerState<MobileMenuTab> {
  final Set<String> _selectedIds = <String>{};
  String _search = '';
  bool _onlyWithRecipes = false;

  Future<void> _showEditor({MenuItemRow? existing}) async {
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
    String catKey = existing?.categoryKey ?? 'auto';
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext _, StateSetter setLocal) => SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: EdgeInsetsDirectional.fromSTEB(
              16,
              12,
              16,
              16 + MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  existing == null ? 'إضافة صنف' : 'تعديل صنف',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 10),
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
                  initialValue: catKey,
                  menuMaxHeight: 340,
                  decoration: const InputDecoration(
                    contentPadding: EdgeInsetsDirectional.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  items: <DropdownMenuItem<String>>[
                    DropdownMenuItem<String>(
                      value: 'auto',
                      child: _MobileCategoryOptionRow(
                        icon: AppIcons.palette,
                        label: 'تلقائي حسب الاسم',
                        color: AppTokens.of(ctx).isDark
                            ? AppTokens.of(ctx).accent
                            : AppTokens.of(ctx).accentStrong,
                      ),
                    ),
                    ...MenuCategoryCatalog.categories.map(
                      (c) => DropdownMenuItem<String>(
                        value: c.key,
                        child: _MobileCategoryOptionRow(
                          icon: c.icon,
                          label: c.label,
                          color: MenuCategoryCatalog.accentColor(
                            AppTokens.of(ctx),
                            c.key,
                          ),
                        ),
                      ),
                    ),
                    DropdownMenuItem<String>(
                      value: 'other',
                      child: _MobileCategoryOptionRow(
                        icon: AppIcons.tag,
                        label: 'أخرى',
                        color: AppTokens.of(ctx).textSecondary,
                      ),
                    ),
                  ],
                  onChanged: (String? v) {
                    if (v != null) setLocal(() => catKey = v);
                  },
                ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: () async {
                    try {
                      await ref.read(inventoryBomProvider.notifier).saveMenuItem(
                        existingId: existing?.id,
                        name: nameCtrl.text,
                        salePricePiasters: Money.parseEgp(priceCtrl.text).piasters,
                        categoryKey: catKey,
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
        ),
      ),
    );
    nameCtrl.dispose();
    priceCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final MobileDesignSystem ms = MobileDesignSystem.of(context);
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
          return _search.isEmpty || m.name.toLowerCase().contains(_search);
        })
        .toList(growable: false);

    return Column(
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: TextField(
                onChanged: (v) => setState(() => _search = v.trim().toLowerCase()),
                decoration: const InputDecoration(
                  hintText: 'بحث عن صنف...',
                  isDense: true,
                  prefixIcon: Icon(AppIcons.search, size: 18),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: ms.minTouchTarget,
              child: FilledButton.icon(
                onPressed: () => unawaited(_showEditor()),
                icon: AppIcons.build(AppIcons.add, size: 16, color: tokens.onAccent),
                label: const Text('صنف'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilterChip(
            selected: _onlyWithRecipes,
            showCheckmark: false,
            materialTapTargetSize: MaterialTapTargetSize.padded,
            avatar: AppIcons.build(
              AppIcons.flask,
              size: 16,
              color: _onlyWithRecipes
                  ? (tokens.isDark ? tokens.accent : tokens.accentStrong)
                  : tokens.textSecondary,
            ),
            label: Text(
              'الوصفات ($withRecipesCount)',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                color: _onlyWithRecipes
                    ? (tokens.isDark ? tokens.accent : tokens.accentStrong)
                    : tokens.textPrimary,
              ),
            ),
            selectedColor: tokens.accentSoft,
            backgroundColor: tokens.surface,
            side: BorderSide(
              color: _onlyWithRecipes ? tokens.accent : tokens.borderSubtle,
            ),
            onSelected: (bool v) => setState(() => _onlyWithRecipes = v),
          ),
        ),
        if (_selectedIds.isNotEmpty) ...<Widget>[
          const SizedBox(height: 8),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: tokens.danger,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () async {
              final bool ok = await ref.read(queuedDialogProvider.notifier).showConfirm(
                title: 'حذف المختار',
                message: 'حذف ${_selectedIds.length} صنفاً؟',
                tone: DialogTone.danger,
              );
              if (!ok || !mounted) return;
              await ref
                  .read(inventoryBomProvider.notifier)
                  .bulkDeleteMenuItems(_selectedIds);
              setState(_selectedIds.clear);
            },
            icon: AppIcons.build(
              AppIcons.delete,
              size: 16,
              color: Theme.of(context).colorScheme.onError,
            ),
            label: Text('حذف المختار (${_selectedIds.length})'),
          ),
        ],
        const SizedBox(height: 10),
        Expanded(
          child: filtered.isEmpty
              ? const Center(child: Text('لا توجد أصناف مطابقة.'))
              : ListView.separated(
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (BuildContext _, int i) {
                    final MenuItemRow m = filtered[i];
                    final MenuCategoryDef cat =
                        MenuCategoryCatalog.byKey(m.categoryKey);
                    final bool checked = _selectedIds.contains(m.id);
                    return Container(
                      decoration: BoxDecoration(
                        color: tokens.surface,
                        borderRadius: BorderRadius.circular(ms.controlRadius),
                        border: Border.all(color: tokens.borderSubtle),
                      ),
                      child: ListTile(
                        minTileHeight: 56,
                        leading: Checkbox(
                          value: checked,
                          onChanged: (bool? v) => setState(() {
                            if (v == true) {
                              _selectedIds.add(m.id);
                            } else {
                              _selectedIds.remove(m.id);
                            }
                          }),
                        ),
                        title: Row(
                          children: <Widget>[
                            AppIcons.build(
                              cat.icon,
                              size: 18,
                              color: MenuCategoryCatalog.accentColor(
                                tokens,
                                m.categoryKey,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                m.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        subtitle: Text(
                          '${cat.label} · ${Money.fromPiasters(m.salePricePiasters).formatEgp()}'
                          '${(widget.state.recipesByMenuItem[m.id]?.isNotEmpty ?? false) ? ' · ${widget.state.recipesByMenuItem[m.id]!.length} مكوّنات' : ''}',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            if (!m.isDirectStock)
                              IconButton(
                                tooltip: 'الوصفة',
                                onPressed: () => unawaited(
                                  showMobileRecipeEditorSheet(context, ref, m),
                                ),
                                icon: AppIcons.build(
                                  AppIcons.flask,
                                  size: 19,
                                  color: (widget.state.recipesByMenuItem[m.id]?.isNotEmpty ?? false)
                                      ? tokens.accent
                                      : tokens.textSecondary,
                                ),
                              ),
                            IconButton(
                              onPressed: () => unawaited(_showEditor(existing: m)),
                              icon: AppIcons.build(AppIcons.edit, size: 18),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _MobileCategoryOptionRow extends StatelessWidget {
  const _MobileCategoryOptionRow({required this.icon, required this.label, required this.color});
  final AppIcon icon;
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(color: color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(9)),
        child: Center(child: AppIcons.build(icon, size: 17, color: color)),
      ),
      const SizedBox(width: 10),
      Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
    ],
  );
}
