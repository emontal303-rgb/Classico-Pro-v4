import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/accounting/money_input_formatter.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/settings/branch_scope_controller.dart';
import 'package:classico_pro/core/settings/identity_pricing_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/desktop/common/desktop_data_grid.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Desktop device pricing types manager (`PS4/PS5 Single/Multi`, tables, custom)
/// moved cleanly into the `القائمة` hub as its 4th sub-tab.
class DesktopDevicePricingTab extends ConsumerStatefulWidget {
  const DesktopDevicePricingTab({super.key});

  @override
  ConsumerState<DesktopDevicePricingTab> createState() =>
      _DesktopDevicePricingTabState();
}

class _DesktopDevicePricingTabState
    extends ConsumerState<DesktopDevicePricingTab> {
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(
      () => ref.read(identityPricingProvider.notifier).refresh(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final IdentityPricingState state = ref.watch(identityPricingProvider);
    final bool readOnly = ref.watch(branchScopeProvider).isReadOnlyView;
    final Color accentFg = tokens.isDark ? tokens.accent : tokens.accentStrong;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: <Widget>[
            Text(
              'تسعير الأجهزة (PS4 / PS5 / ترابيزات / مخصص)',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            FilledButton.icon(
              onPressed: readOnly ? null : () => _openPricingEditor(null),
              icon: AppIcons.build(AppIcons.add, size: 16, color: tokens.onAccent),
              label: const Text('إضافة فئة تسعير'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: tokens.borderSubtle),
            ),
            child: DesktopDataGrid(
              minWidth: 560,
              columns: const <DesktopGridColumn>[
                DesktopGridColumn(label: 'اسم الفئة / نوع الجهاز', flex: 2),
                DesktopGridColumn(label: 'التصنيف', fixedWidth: 130),
                DesktopGridColumn(label: 'سعر الساعة', fixedWidth: 140),
                DesktopGridColumn(
                  label: 'إجراءات',
                  fixedWidth: 126,
                  alignment: AlignmentDirectional.center,
                ),
              ],
              rows: state.pricingTypes
                  .map(
                    (DevicePricingTypeRow pt) => DesktopGridRow(
                      cells: <Widget>[
                        Text(pt.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text(switch (pt.category) {
                          'playstation' => 'بلايستيشن',
                          'table' => 'ترابيزة',
                          _ => 'أخرى',
                        }),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            Money.fromPiasters(pt.hourlyRatePiasters).formatEgp(),
                            style: AppTypography.tabular(
                              TextStyle(fontWeight: FontWeight.w800, color: accentFg),
                            ),
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            IconButton(
                              tooltip: 'تعديل فئة التسعير',
                              onPressed: readOnly ? null : () => _openPricingEditor(pt),
                              icon: AppIcons.build(AppIcons.edit, size: 18),
                            ),
                            IconButton(
                              tooltip: 'حذف فئة التسعير',
                              onPressed: readOnly ? null : () => _confirmDeletePricing(pt),
                              icon: AppIcons.build(AppIcons.delete, size: 18, color: tokens.danger),
                            ),
                          ],
                        ),
                      ],
                    ),
                  )
                  .toList(growable: false),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _openPricingEditor(DevicePricingTypeRow? existing) async {
    final TextEditingController nameCtrl = TextEditingController(text: existing?.name ?? '');
    final TextEditingController rateCtrl = TextEditingController(
      text: existing == null
          ? '50.00'
          : Money.fromPiasters(existing.hourlyRatePiasters).formatEgp(withCurrency: false),
    );
    String category = existing?.category ?? 'playstation';
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setLocal) => AlertDialog(
          title: Text(existing == null ? 'إضافة نوع جهاز جديد' : 'تعديل فئة التسعير'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'الاسم (مثال: PS5 VIP)'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: rateCtrl,
                  textDirection: TextDirection.ltr,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: const <MoneyTextInputFormatter>[MoneyTextInputFormatter()],
                  decoration: const InputDecoration(labelText: 'سعر الساعة (ج.م)'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'التصنيف'),
                  items: const <DropdownMenuItem<String>>[
                    DropdownMenuItem(value: 'playstation', child: Text('بلايستيشن')),
                    DropdownMenuItem(value: 'table', child: Text('ترابيزة')),
                    DropdownMenuItem(value: 'other', child: Text('أخرى')),
                  ],
                  onChanged: (String? v) => setLocal(() => category = v ?? 'playstation'),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('حفظ')),
          ],
        ),
      ),
    );
    if (ok == true) {
      int piasters = 0;
      try {
        piasters = Money.parseEgp(rateCtrl.text.trim()).piasters;
      } on Exception {
        if (mounted) ref.read(toastProvider.notifier).error('سعر الساعة غير صالح.');
        nameCtrl.dispose();
        rateCtrl.dispose();
        return;
      }
      final String? err = await ref.read(identityPricingProvider.notifier).savePricingType(
        existingId: existing?.id,
        name: nameCtrl.text,
        hourlyRatePiasters: piasters,
        category: category,
      );
      if (!mounted) return;
      if (err != null) {
        ref.read(toastProvider.notifier).error(err);
      } else {
        ref.read(toastProvider.notifier).success('تم حفظ فئة التسعير.');
      }
    }
    nameCtrl.dispose();
    rateCtrl.dispose();
  }

  Future<void> _confirmDeletePricing(DevicePricingTypeRow pt) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('حذف فئة التسعير'),
        content: Text('هل تريد حذف فئة «${pt.name}»؟'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('حذف')),
        ],
      ),
    );
    if (ok != true) return;
    final String? err = await ref.read(identityPricingProvider.notifier).deletePricingType(pt.id);
    if (!mounted) return;
    if (err != null) {
      ref.read(toastProvider.notifier).error(err);
    } else {
      ref.read(toastProvider.notifier).success('تم حذف فئة التسعير.');
    }
  }
}
