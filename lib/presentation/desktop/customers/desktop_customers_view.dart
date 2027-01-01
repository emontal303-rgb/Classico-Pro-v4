import 'dart:async';

import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/customers_controller.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/queued_dialog_service.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/desktop/common/desktop_data_grid.dart';
import 'package:classico_pro/presentation/desktop/customers/desktop_customer_editor_dialog.dart';
import 'package:classico_pro/presentation/desktop/customers/desktop_customer_profile_dialog.dart';
import 'package:classico_pro/presentation/desktop/theme/desktop_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Unified Desktop Credit Customers screen (replaces split legacy `clientsDir`
/// + `customers`). Zero double-counting KPIs, credit limits, WhatsApp reminder
/// copy, real RTL A4 PDF statement, and reversal-only account editing.
class DesktopCustomersView extends ConsumerStatefulWidget {
  const DesktopCustomersView({super.key});

  @override
  ConsumerState<DesktopCustomersView> createState() =>
      _DesktopCustomersViewState();
}

class _DesktopCustomersViewState extends ConsumerState<DesktopCustomersView> {
  final TextEditingController _searchCtrl = TextEditingController();
  bool _showArchived = false;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() => ref.read(customersProvider.notifier).refresh());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _archiveCustomer(CustomerRow c) async {
    final bool ok = await ref.read(queuedDialogProvider.notifier).showConfirm(
      title: 'تصفية وأرشفة عميل',
      message: 'سيتم أرشفة "${c.name}" (يتطلب أن يكون الرصيد صفراً).',
      tone: DialogTone.warning,
      confirmLabel: 'أرشفة',
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(customersProvider.notifier).archiveIfZero(c.id);
      if (mounted) ref.read(toastProvider.notifier).success('تمت الأرشفة بنجاح.');
    } on Exception catch (e) {
      if (mounted) ref.read(toastProvider.notifier).error('$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final DesktopDesignSystem ds = DesktopDesignSystem.of(context);
    final CustomersState st = ref.watch(customersProvider);
    final StaffSession? staff = ref.watch(activeStaffSessionProvider);
    final String q = _searchCtrl.text.trim().toLowerCase();

    final List<CustomerRow> filtered = st.customers
        .where((CustomerRow c) {
          if (!_showArchived && c.isArchived) return false;
          if (q.isEmpty) return true;
          return c.name.toLowerCase().contains(q) || (c.phone ?? '').contains(q);
        })
        .toList(growable: false);

    return Padding(
      padding: EdgeInsetsDirectional.all(ds.panelPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              _KpiCard(
                label: 'إجمالي الديون',
                value: Money.fromPiasters(st.totalDebtPiasters).formatEgp(),
                color: tokens.danger,
              ),
              const SizedBox(width: 10),
              _KpiCard(
                label: 'إجمالي تحصيل اليوم',
                value: Money.fromPiasters(st.collectedTodayPiasters).formatEgp(),
                color: tokens.success,
              ),
              const SizedBox(width: 10),
              _KpiCard(
                label: 'صافي المتبقي',
                value: Money.fromPiasters(st.netRemainingPiasters).formatEgp(),
                color: tokens.accent,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              SizedBox(
                width: 260,
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: 'بحث بالاسم أو الهاتف...',
                    isDense: true,
                    prefixIcon: Icon(AppIcons.search, size: 18),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilterChip(
                label: const Text('إظهار المؤرشفين'),
                selected: _showArchived,
                onSelected: (bool v) => setState(() => _showArchived = v),
              ),
              const Spacer(),
              FilledButton.icon(
                onPressed: () =>
                    unawaited(showDesktopCustomerEditorDialog(context, ref)),
                icon: AppIcons.build(
                  AppIcons.userPlus,
                  size: 16,
                  color: tokens.onAccent,
                ),
                label: const Text('إضافة عميل'),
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
                  minWidth: 740,
                  columns: const <DesktopGridColumn>[
                    DesktopGridColumn(label: 'العميل', flex: 3),
                    DesktopGridColumn(label: 'الهاتف', flex: 2),
                    DesktopGridColumn(label: 'حد الائتمان', flex: 1),
                    DesktopGridColumn(label: 'الرصيد المتبقي', flex: 2),
                    DesktopGridColumn(label: 'إجراءات', fixedWidth: 260),
                  ],
                  rows: filtered
                      .map((CustomerRow c) {
                        return DesktopGridRow(
                          key: ValueKey<String>(c.id),
                          cells: <Widget>[
                            Text(
                              c.isArchived ? '${c.name} (مؤرشف)' : c.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(c.phone ?? '—'),
                            ),
                            Text(
                              c.creditLimitPiasters == 0
                                  ? 'مفتوح'
                                  : Money.fromPiasters(
                                      c.creditLimitPiasters,
                                    ).formatEgp(),
                            ),
                            Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(
                                Money.fromPiasters(c.balancePiasters).formatEgp(),
                                style: AppTypography.tabular(
                                  Theme.of(context).textTheme.bodyMedium ??
                                      const TextStyle(fontSize: 13),
                                ).copyWith(
                                  color: c.balancePiasters > 0
                                      ? tokens.danger
                                      : tokens.success,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                FilledButton.tonalIcon(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: tokens.accentSoft,
                                    foregroundColor: tokens.isDark ? tokens.accent : tokens.accentStrong,
                                    minimumSize: const Size(0, 34),
                                    padding: const EdgeInsetsDirectional.symmetric(horizontal: 12),
                                    textStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  onPressed: () => unawaited(
                                    showDialog<void>(
                                      context: context,
                                      builder: (BuildContext _) =>
                                          DesktopCustomerProfileDialog(
                                            customerId: c.id,
                                          ),
                                    ),
                                  ),
                                  icon: AppIcons.build(
                                    AppIcons.wallet,
                                    size: 15,
                                    color: tokens.isDark ? tokens.accent : tokens.accentStrong,
                                  ),
                                  label: const Text('عرض الحساب'),
                                ),
                                IconButton(
                                  tooltip: 'تعديل',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => unawaited(
                                    showDesktopCustomerEditorDialog(
                                      context,
                                      ref,
                                      existing: c,
                                    ),
                                  ),
                                  icon: AppIcons.build(
                                    AppIcons.edit,
                                    size: 15,
                                    color: tokens.accent,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'نسخ تذكير واتساب',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () {
                                    final String msg =
                                        CustomersController.buildWhatsAppReminder(
                                          businessName:
                                              staff?.businessName ?? 'Classico Pro',
                                          customer: c,
                                        );
                                    unawaited(
                                      Clipboard.setData(ClipboardData(text: msg)),
                                    );
                                    ref
                                        .read(toastProvider.notifier)
                                        .success('تم نسخ تذكير الواتساب.');
                                  },
                                  icon: AppIcons.build(
                                    AppIcons.whatsapp,
                                    size: 16,
                                    color: tokens.success,
                                  ),
                                ),
                                if (!c.isArchived && c.balancePiasters == 0)
                                  IconButton(
                                    tooltip: 'أرشفة',
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () => unawaited(_archiveCustomer(c)),
                                    icon: AppIcons.build(
                                      AppIcons.archiveBox,
                                      size: 15,
                                      color: tokens.warning,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        );
                      })
                      .toList(growable: false),
                  emptyChild: const Center(child: Text('لا يوجد عملاء مطابقون.')),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsetsDirectional.all(14),
        decoration: BoxDecoration(
          color: tokens.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: tokens.borderSubtle),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(label, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 4),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                value,
                style: AppTypography.tabular(
                  Theme.of(context).textTheme.headlineSmall ??
                      const TextStyle(fontSize: 20),
                ).copyWith(color: color, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
