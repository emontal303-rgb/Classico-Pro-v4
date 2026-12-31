import 'dart:async';

import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/customers_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/mobile/customers/mobile_customer_profile_sheet.dart';
import 'package:classico_pro/presentation/mobile/theme/mobile_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MobileCustomersView extends ConsumerStatefulWidget {
  const MobileCustomersView({super.key});

  @override
  ConsumerState<MobileCustomersView> createState() =>
      _MobileCustomersViewState();
}

class _MobileCustomersViewState extends ConsumerState<MobileCustomersView> {
  String _search = '';

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() => ref.read(customersProvider.notifier).refresh());
  }

  Future<void> _addCustomer() async {
    final TextEditingController nameCtrl = TextEditingController();
    final TextEditingController phoneCtrl = TextEditingController();
    final TextEditingController limitCtrl = TextEditingController(text: '0');
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            16,
            16,
            16,
            16 + MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text('إضافة عميل', style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 10),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'اسم العميل'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: phoneCtrl,
                textDirection: TextDirection.ltr,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'الهاتف'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: limitCtrl,
                textDirection: TextDirection.ltr,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'الحد الائتماني (ج)'),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: () async {
                  try {
                    await ref.read(customersProvider.notifier).saveCustomer(
                      name: nameCtrl.text,
                      phone: phoneCtrl.text,
                      creditLimitPiasters: limitCtrl.text.trim().isEmpty
                          ? 0
                          : Money.parseEgp(limitCtrl.text).piasters,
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
    );
    nameCtrl.dispose();
    phoneCtrl.dispose();
    limitCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final MobileDesignSystem ms = MobileDesignSystem.of(context);
    final CustomersState st = ref.watch(customersProvider);
    final List<CustomerRow> filtered = st.customers
        .where(
          (c) =>
              !c.isArchived &&
              (_search.isEmpty ||
                  c.name.toLowerCase().contains(_search) ||
                  (c.phone ?? '').contains(_search)),
        )
        .toList(growable: false);

    return RefreshIndicator(
      onRefresh: () => ref.read(customersProvider.notifier).refresh(),
      child: ListView(
        padding: EdgeInsetsDirectional.all(ms.screenPadding),
        children: <Widget>[
          Row(
            children: <Widget>[
              _MiniKpi('الديون', st.totalDebtPiasters, tokens.danger),
              const SizedBox(width: 8),
              _MiniKpi('تحصيل اليوم', st.collectedTodayPiasters, tokens.success),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  onChanged: (v) => setState(() => _search = v.trim().toLowerCase()),
                  decoration: const InputDecoration(
                    hintText: 'بحث عن عميل...',
                    isDense: true,
                    prefixIcon: Icon(AppIcons.search, size: 18),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: ms.minTouchTarget,
                child: FilledButton.icon(
                  onPressed: () => unawaited(_addCustomer()),
                  icon: AppIcons.build(AppIcons.userPlus, size: 18, color: tokens.onAccent),
                  label: const Text('عميل'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final CustomerRow c in filtered)
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 8),
              child: Material(
                color: tokens.surface,
                borderRadius: BorderRadius.circular(ms.cardRadius),
                child: InkWell(
                  borderRadius: BorderRadius.circular(ms.cardRadius),
                  onTap: () => unawaited(
                    showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      builder: (BuildContext _) =>
                          MobileCustomerProfileSheet(customerId: c.id),
                    ),
                  ),
                  child: Container(
                    padding: EdgeInsetsDirectional.all(ms.cardPadding),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(ms.cardRadius),
                      border: Border.all(color: tokens.borderSubtle),
                    ),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                c.name,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              if (c.phone != null && c.phone!.isNotEmpty)
                                Directionality(
                                  textDirection: TextDirection.ltr,
                                  child: Text(
                                    c.phone!,
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            Money.fromPiasters(c.balancePiasters).formatEgp(),
                            style: AppTypography.tabular(
                              Theme.of(context).textTheme.titleMedium ??
                                  const TextStyle(fontSize: 15),
                            ).copyWith(
                              color: c.balancePiasters > 0
                                  ? tokens.danger
                                  : tokens.success,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MiniKpi extends StatelessWidget {
  const _MiniKpi(this.label, this.piasters, this.color);
  final String label;
  final int piasters;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsetsDirectional.all(12),
        decoration: BoxDecoration(
          color: tokens.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: tokens.borderSubtle),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(label, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 2),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                Money.fromPiasters(piasters).formatEgp(),
                style: AppTypography.tabular(
                  Theme.of(context).textTheme.titleMedium ??
                      const TextStyle(fontSize: 16),
                ).copyWith(color: color, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
