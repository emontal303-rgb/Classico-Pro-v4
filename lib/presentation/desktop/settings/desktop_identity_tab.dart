import 'dart:io';

import 'package:classico_pro/core/accounting/money.dart';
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

class DesktopIdentityTab extends ConsumerStatefulWidget {
  const DesktopIdentityTab({super.key});

  @override
  ConsumerState<DesktopIdentityTab> createState() => _DesktopIdentityTabState();
}

class _DesktopIdentityTabState extends ConsumerState<DesktopIdentityTab> {
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _logoPathCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() async {
      await ref.read(identityPricingProvider.notifier).refresh();
      if (!mounted) return;
      _nameCtrl.text = ref.read(identityPricingProvider).businessName;
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _logoPathCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final IdentityPricingState state = ref.watch(identityPricingProvider);
    final bool readOnly = ref.watch(branchScopeProvider).isReadOnlyView;
    final File? logoFile =
        state.logoPath != null && File(state.logoPath!).existsSync()
        ? File(state.logoPath!)
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Identity card
        Container(
          padding: const EdgeInsetsDirectional.all(14),
          decoration: BoxDecoration(
            color: tokens.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: tokens.borderSubtle),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: tokens.surfaceElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: tokens.borderSubtle),
                ),
                clipBehavior: Clip.antiAlias,
                child: logoFile != null
                    ? Image.file(
                        logoFile,
                        fit: BoxFit.cover,
                        semanticLabel: 'شعار النشاط التجاري',
                      )
                    : Center(
                        child: AppIcons.build(
                          AppIcons.imageIcon,
                          size: 28,
                          color: tokens.textMuted,
                        ),
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    SizedBox(
                      width: 240,
                      child: TextField(
                        controller: _nameCtrl,
                        enabled: !readOnly,
                        decoration: const InputDecoration(
                          labelText: 'اسم البرنامج / النشاط التجاري',
                          isDense: true,
                        ),
                      ),
                    ),
                    FilledButton(
                      onPressed: readOnly
                          ? null
                          : () async {
                              final String? err = await ref
                                  .read(identityPricingProvider.notifier)
                                  .updateBusinessName(_nameCtrl.text);
                              if (!mounted) return;
                              if (err != null) {
                                ref.read(toastProvider.notifier).error(err);
                              } else {
                                ref.read(toastProvider.notifier).success('تم حفظ اسم النشاط.');
                              }
                            },
                      child: const Text('حفظ الاسم'),
                    ),
                    SizedBox(
                      width: 230,
                      child: TextField(
                        controller: _logoPathCtrl,
                        enabled: !readOnly,
                        decoration: const InputDecoration(
                          labelText: 'مسار صورة الشعار (PNG/JPG)',
                          isDense: true,
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: readOnly
                          ? null
                          : () async {
                              final String? err = await ref
                                  .read(identityPricingProvider.notifier)
                                  .importLogoFromPath(_logoPathCtrl.text);
                              if (!mounted) return;
                              if (err != null) {
                                ref.read(toastProvider.notifier).error(err);
                              } else {
                                _logoPathCtrl.clear();
                                ref.read(toastProvider.notifier).success('تم ضغط وحفظ الشعار كملف خارج قاعدة البيانات.');
                              }
                            },
                      icon: AppIcons.build(AppIcons.upload, size: 15),
                      label: const Text('استيراد الشعار'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Dynamic device_pricing_types manager
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                'إعدادات تسعير الأجهزة (PS4 / PS5 / مخصص)',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const Spacer(),
            FilledButton.icon(
              onPressed: readOnly ? null : () => _openPricingEditor(null),
              icon: AppIcons.build(AppIcons.add, size: 16, color: tokens.onAccent),
              label: const Text('إضافة فئة تسعير'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: tokens.borderSubtle),
            ),
            child: DesktopDataGrid(
              minWidth: 520,
              columns: const <DesktopGridColumn>[
                DesktopGridColumn(label: 'اسم الفئة / نوع الجهاز', flex: 2),
                DesktopGridColumn(label: 'التصنيف', fixedWidth: 120),
                DesktopGridColumn(label: 'سعر الساعة', fixedWidth: 120),
                DesktopGridColumn(label: 'إجراءات', fixedWidth: 110, alignment: AlignmentDirectional.center),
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
                              TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: tokens.accent),
                            ),
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            IconButton(
                              tooltip: 'تعديل فئة التسعير',
                              onPressed: readOnly ? null : () => _openPricingEditor(pt),
                              icon: AppIcons.build(AppIcons.edit, size: 17),
                            ),
                            IconButton(
                              tooltip: 'حذف فئة التسعير',
                              onPressed: readOnly
                                  ? null
                                  : () => _confirmDeletePricing(pt),
                              icon: AppIcons.build(
                                AppIcons.delete,
                                size: 17,
                                color: tokens.danger,
                              ),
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
    final TextEditingController nameCtrl = TextEditingController(
      text: existing?.name ?? '',
    );
    final TextEditingController rateCtrl = TextEditingController(
      text: existing == null
          ? '50.00'
          : (existing.hourlyRatePiasters / 100).toStringAsFixed(2),
    );
    String category = existing?.category ?? 'playstation';
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setLocal) => AlertDialog(
          title: Text(existing == null ? 'إضافة نوع جهاز جديد' : 'تعديل فئة التسعير'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'الاسم (مثال: PS5 VIP)',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: rateCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'سعر الساعة (ج.م)',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'التصنيف', isDense: true),
                  items: const <DropdownMenuItem<String>>[
                    DropdownMenuItem(value: 'playstation', child: Text('بلايستيشن')),
                    DropdownMenuItem(value: 'table', child: Text('ترابيزة')),
                    DropdownMenuItem(value: 'other', child: Text('أخرى')),
                  ],
                  onChanged: (String? v) =>
                      setLocal(() => category = v ?? 'playstation'),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      int piasters = 0;
      try {
        piasters = Money.parseEgp(rateCtrl.text.trim()).piasters;
      } on Exception {
        if (mounted) {
          ref.read(toastProvider.notifier).error('سعر الساعة غير صالح.');
        }
        nameCtrl.dispose();
        rateCtrl.dispose();
        return;
      }
      final String? err = await ref
          .read(identityPricingProvider.notifier)
          .savePricingType(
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
    final String? err = await ref
        .read(identityPricingProvider.notifier)
        .deletePricingType(pt.id);
    if (!mounted) return;
    if (err != null) {
      ref.read(toastProvider.notifier).error(err);
    } else {
      ref.read(toastProvider.notifier).success('تم حذف فئة التسعير.');
    }
  }
}
