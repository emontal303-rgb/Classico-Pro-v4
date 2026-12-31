import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/accounting/money_input_formatter.dart';
import 'package:classico_pro/core/catalog/menu_category_catalog.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/inventory_bom_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Opens the desktop Menu Item add/edit dialog with smart category icons and
/// optional direct-stock binding.
Future<void> showDesktopMenuItemDialog({
  required BuildContext context,
  required WidgetRef ref,
  required InventoryBomState state,
  MenuItemRow? existing,
}) async {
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
        title: Row(
          children: <Widget>[
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppTokens.of(ctx).accentSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(
                child: AppIcons.build(
                  existing == null ? AppIcons.add : AppIcons.edit,
                  size: 18,
                  color: AppTokens.of(ctx).accent,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(existing == null ? 'إضافة صنف جديد' : 'تعديل صنف'),
          ],
        ),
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
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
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
                    contentPadding: EdgeInsetsDirectional.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  items: <DropdownMenuItem<String>>[
                    DropdownMenuItem<String>(
                      value: 'auto',
                      child: _CategoryOptionRow(
                        icon: AppIcons.palette,
                        label: 'تلقائي حسب الاسم',
                        color: AppTokens.of(ctx).isDark
                            ? AppTokens.of(ctx).accent
                            : AppTokens.of(ctx).accentStrong,
                      ),
                    ),
                    ...MenuCategoryCatalog.categories.map(
                      (MenuCategoryDef c) => DropdownMenuItem<String>(
                        value: c.key,
                        child: _CategoryOptionRow(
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
                  title: const Text('سحب مباشر من خامة (كانز/مياه/فتلة مفردة)'),
                  onChanged: (bool? v) => setLocal(() => isDirect = v ?? false),
                ),
                if (isDirect)
                  DropdownButtonFormField<String?>(
                    initialValue: directIngId,
                    decoration: const InputDecoration(
                      labelText: 'الخامة المرتبطة',
                    ),
                    items: state.ingredients
                        .map(
                          (RawIngredientRow i) => DropdownMenuItem<String?>(
                            value: i.id,
                            child: Text(
                              '${i.name} (${state.unitLabelFor(i)})',
                            ),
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

class _CategoryOptionRow extends StatelessWidget {
  const _CategoryOptionRow({
    required this.icon,
    required this.label,
    required this.color,
  });

  final AppIcon icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Center(child: AppIcons.build(icon, size: 16, color: color)),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    ],
  );
}
