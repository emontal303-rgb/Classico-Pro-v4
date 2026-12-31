import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/accounting/money_input_formatter.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/settings/branch_scope_controller.dart';
import 'package:classico_pro/core/settings/identity_pricing_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Touch-first Android device pricing manager moved into the `القائمة` hub.
class MobileDevicePricingTab extends ConsumerStatefulWidget {
  const MobileDevicePricingTab({super.key});

  @override
  ConsumerState<MobileDevicePricingTab> createState() =>
      _MobileDevicePricingTabState();
}

class _MobileDevicePricingTabState
    extends ConsumerState<MobileDevicePricingTab> {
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

    return ListView(
      children: <Widget>[
        SizedBox(
          height: 48,
          child: FilledButton.icon(
            onPressed: readOnly ? null : () => _openEditor(null),
            icon: AppIcons.build(AppIcons.add, size: 18, color: tokens.onAccent),
            label: const Text('إضافة فئة تسعير'),
          ),
        ),
        const SizedBox(height: 10),
        for (final DevicePricingTypeRow pt in state.pricingTypes)
          Card(
            margin: const EdgeInsetsDirectional.only(bottom: 8),
            child: ListTile(
              title: Text(pt.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(switch (pt.category) {
                'playstation' => 'بلايستيشن',
                'table' => 'ترابيزة',
                _ => 'أخرى',
              }),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      Money.fromPiasters(pt.hourlyRatePiasters).formatEgp(),
                      style: AppTypography.tabular(
                        TextStyle(color: accentFg, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                  if (!readOnly) ...<Widget>[
                    IconButton(
                      tooltip: 'تعديل',
                      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                      onPressed: () => _openEditor(pt),
                      icon: AppIcons.build(AppIcons.edit, size: 18),
                    ),
                    IconButton(
                      tooltip: 'حذف',
                      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                      onPressed: () => _delete(pt),
                      icon: AppIcons.build(AppIcons.delete, size: 18, color: tokens.danger),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _openEditor(DevicePricingTypeRow? existing) async {
    final TextEditingController nameCtrl = TextEditingController(text: existing?.name ?? '');
    final TextEditingController rateCtrl = TextEditingController(
      text: existing == null
          ? '50.00'
          : Money.fromPiasters(existing.hourlyRatePiasters).formatEgp(withCurrency: false),
    );
    String category = existing?.category ?? 'playstation';
    final bool? ok = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setLocal) => SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: EdgeInsetsDirectional.fromSTEB(
              16, 12, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(existing == null ? 'إضافة فئة تسعير' : 'تعديل فئة التسعير', style: Theme.of(ctx).textTheme.titleLarge),
                const SizedBox(height: 12),
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'الاسم (مثال: PS5 VIP)')),
                const SizedBox(height: 10),
                TextField(
                  controller: rateCtrl,
                  textDirection: TextDirection.ltr,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: const <MoneyTextInputFormatter>[MoneyTextInputFormatter()],
                  decoration: const InputDecoration(labelText: 'سعر الساعة (ج.م)'),
                ),
                const SizedBox(height: 10),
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
                const SizedBox(height: 14),
                SizedBox(
                  height: 48,
                  child: FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('حفظ')),
                ),
              ],
            ),
          ),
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

  Future<void> _delete(DevicePricingTypeRow pt) async {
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
