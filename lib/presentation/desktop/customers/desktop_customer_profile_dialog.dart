import 'dart:async';

import 'package:classico_pro/core/accounting/business_clock.dart';
import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/customers_controller.dart';
import 'package:classico_pro/core/printing/bw_pdf_builder.dart';
import 'package:classico_pro/core/printing/document_print_service.dart';
import 'package:classico_pro/core/printing/print_models.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/queued_dialog_service.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Full Desktop Customer Profile dialog:
/// - Direct order debt (real `lounge_invoice` + BOM deduction!)
/// - Record payment (cash / instapay / wallet, overpayment guard!)
/// - Real B&W A4 PDF statement printing (fixing legacy fake toast!)
/// - WhatsApp reminder copy
/// - Immutable ledger table with admin-only append-only reversal!
class DesktopCustomerProfileDialog extends ConsumerStatefulWidget {
  const DesktopCustomerProfileDialog({
    super.key,
    required this.customerId,
  });

  final String customerId;

  @override
  ConsumerState<DesktopCustomerProfileDialog> createState() =>
      _DesktopCustomerProfileDialogState();
}

class _DesktopCustomerProfileDialogState
    extends ConsumerState<DesktopCustomerProfileDialog> {
  final TextEditingController _payCtrl = TextEditingController();
  final TextEditingController _noteCtrl = TextEditingController();
  List<CustomerLedgerRow> _ledger = <CustomerLedgerRow>[];
  bool _loadingLedger = true;
  String _payMethod = 'cash';
  MenuItemRow? _selectedItem;
  int _orderQty = 1;

  @override
  void initState() {
    super.initState();
    unawaited(_loadLedger());
  }

  @override
  void dispose() {
    _payCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadLedger() async {
    setState(() => _loadingLedger = true);
    final List<CustomerLedgerRow> rows = await ref
        .read(customersProvider.notifier)
        .loadLedger(widget.customerId);
    if (mounted) {
      setState(() {
        _ledger = rows;
        _loadingLedger = false;
      });
    }
  }

  Future<void> _printStatement(CustomerRow customer) async {
    try {
      final CustomerStatementDocument doc = await ref
          .read(customersProvider.notifier)
          .buildStatementDocument(customer);
      await ref.read(documentPrintServiceProvider).printCustomerStatement(doc);
    } on Exception catch (e) {
      if (mounted) ref.read(toastProvider.notifier).error('$e');
    }
  }

  Future<void> _recordPayment(CustomerRow customer) async {
    try {
      final int amount = Money.parseEgp(_payCtrl.text).piasters;
      await ref.read(customersProvider.notifier).recordPayment(
        customerId: customer.id,
        amountPiasters: amount,
        method: _payMethod,
        notes: _noteCtrl.text,
      );
      _payCtrl.clear();
      _noteCtrl.clear();
      await _loadLedger();
      if (mounted) ref.read(toastProvider.notifier).success('تم تسجيل السداد بنجاح.');
    } on Exception catch (e) {
      if (mounted) ref.read(toastProvider.notifier).error('$e');
    }
  }

  Future<void> _addOrderDebt(CustomerRow customer) async {
    final MenuItemRow? item = _selectedItem;
    if (item == null) return;
    try {
      await ref.read(customersProvider.notifier).addOrderDebt(
        customerId: customer.id,
        menuItemId: item.id,
        qty: _orderQty,
      );
      setState(() => _orderQty = 1);
      await _loadLedger();
      if (mounted) {
        ref.read(toastProvider.notifier).success('تم ترحيل الطلب لحساب العميل وخصم الخامات.');
      }
    } on Exception catch (e) {
      if (mounted) ref.read(toastProvider.notifier).error('$e');
    }
  }

  Future<void> _reverseEntry(CustomerLedgerRow row) async {
    final String? reason = await ref.read(queuedDialogProvider.notifier).showPrompt(
      title: 'عكس حركة مالية',
      message: 'سيتم إنشاء قيد عكسي بدون حذف الحركة الأصلية. اكتب السبب:',
      initialValue: 'تصحيح قيد',
    );
    if (reason == null || !mounted) return;
    try {
      await ref.read(customersProvider.notifier).reversePaymentEntry(
        entry: row,
        reason: reason,
      );
      await _loadLedger();
      if (mounted) ref.read(toastProvider.notifier).success('تم تنفيذ القيد العكسي.');
    } on Exception catch (e) {
      if (mounted) ref.read(toastProvider.notifier).error('$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final CustomersState st = ref.watch(customersProvider);
    final StaffSession? staff = ref.watch(activeStaffSessionProvider);
    final CustomerRow? customer = st.customers
        .where((CustomerRow c) => c.id == widget.customerId)
        .firstOrNull;
    if (customer == null) return const SizedBox.shrink();

    return Dialog(
      backgroundColor: tokens.surface,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780, maxHeight: 620),
        child: Padding(
          padding: const EdgeInsetsDirectional.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  AppIcons.build(AppIcons.users, size: 22, color: tokens.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          customer.name,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        if (customer.phone != null && customer.phone!.isNotEmpty)
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              customer.phone!,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Text(
                    'الرصيد: ${Money.fromPiasters(customer.balancePiasters).formatEgp()}',
                    style: AppTypography.tabular(
                      Theme.of(context).textTheme.titleMedium ??
                          const TextStyle(fontSize: 16),
                    ).copyWith(
                      color: customer.balancePiasters > 0
                          ? tokens.danger
                          : tokens.success,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'نسخ تذكير واتساب',
                    onPressed: () {
                      final String msg = CustomersController.buildWhatsAppReminder(
                        businessName: staff?.businessName ?? 'Classico Pro',
                        customer: customer,
                      );
                      unawaited(Clipboard.setData(ClipboardData(text: msg)));
                      ref.read(toastProvider.notifier).success('تم نسخ رسالة التذكير للواتساب.');
                    },
                    icon: AppIcons.build(AppIcons.whatsapp, size: 20, color: tokens.success),
                  ),
                  IconButton(
                    tooltip: 'طباعة كشف الحساب PDF',
                    onPressed: () => unawaited(_printStatement(customer)),
                    icon: AppIcons.build(AppIcons.print, size: 20, color: tokens.accent),
                  ),
                  IconButton(
                    tooltip: 'إغلاق',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: AppIcons.build(AppIcons.close, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: Container(
                      padding: const EdgeInsetsDirectional.all(10),
                      decoration: BoxDecoration(
                        color: tokens.surfaceElevated,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Text('تسديد نقدي / إلكتروني', style: Theme.of(context).textTheme.labelLarge),
                          const SizedBox(height: 8),
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: TextField(
                                  controller: _payCtrl,
                                  textDirection: TextDirection.ltr,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  decoration: const InputDecoration(labelText: 'المبلغ (ج)', isDense: true),
                                ),
                              ),
                              const SizedBox(width: 6),
                              SizedBox(
                                width: 112,
                                child: DropdownButtonFormField<String>(
                                  isExpanded: true,
                                  initialValue: _payMethod,
                                  isDense: true,
                                  items: const <DropdownMenuItem<String>>[
                                    DropdownMenuItem<String>(value: 'cash', child: Text('كاش')),
                                    DropdownMenuItem<String>(value: 'instapay', child: Text('إنستاباي')),
                                    DropdownMenuItem<String>(value: 'wallet', child: Text('محفظة')),
                                  ],
                                  onChanged: (String? v) {
                                    if (v != null) setState(() => _payMethod = v);
                                  },
                                ),
                              ),
                              const SizedBox(width: 6),
                              FilledButton(
                                onPressed: () => unawaited(_recordPayment(customer)),
                                child: const Text('سداد'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _noteCtrl,
                            decoration: const InputDecoration(
                              labelText: 'ملاحظة السداد (اختياري)',
                              isDense: true,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsetsDirectional.all(10),
                      decoration: BoxDecoration(
                        color: tokens.surfaceElevated,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Text('إضافة طلب مباشر (آجل)', style: Theme.of(context).textTheme.labelLarge),
                          const SizedBox(height: 8),
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: DropdownButtonFormField<MenuItemRow>(
                                  isExpanded: true,
                                  initialValue: _selectedItem,
                                  isDense: true,
                                  hint: const Text('اختر صنفاً'),
                                  items: st.menuItems
                                      .map(
                                        (MenuItemRow m) => DropdownMenuItem<MenuItemRow>(
                                          value: m,
                                          child: Text(
                                            '${m.name} (${Money.fromPiasters(m.salePricePiasters).formatEgp()})',
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      )
                                      .toList(growable: false),
                                  onChanged: (MenuItemRow? m) => setState(() => _selectedItem = m),
                                ),
                              ),
                              const SizedBox(width: 6),
                              FilledButton(
                                onPressed: _selectedItem == null
                                    ? null
                                    : () => unawaited(_addOrderDebt(customer)),
                                child: const Text('إضافة'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: _loadingLedger
                    ? const Center(child: CircularProgressIndicator())
                    : _ledger.isEmpty
                    ? const Center(child: Text('لا توجد حركات مسجلة في دفتر العميل.'))
                    : ListView.separated(
                        itemCount: _ledger.length,
                        separatorBuilder: (_, _) => Divider(color: tokens.borderSubtle, height: 1),
                        itemBuilder: (BuildContext _, int i) {
                          final CustomerLedgerRow r = _ledger[i];
                          final bool isPayment = r.amountPiasters < 0;
                          return ListTile(
                            dense: true,
                            title: Text(
                              '${CustomersController.entryTypeLabelAr(r.entryType)} — ${r.description}',
                            ),
                            subtitle: Text(
                              '${BwPdfBuilder.formatTimestamp(BusinessClock.toCairoWallTime(r.postedAt))} · الموظف: ${st.staffNames[r.processedByUserId] ?? '—'}',
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: <Widget>[
                                    Text(
                                      '${r.amountPiasters > 0 ? '+' : ''}${Money.fromPiasters(r.amountPiasters).formatEgp()}',
                                      style: TextStyle(
                                        color: isPayment ? tokens.success : tokens.danger,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    Text(
                                      'رصيد: ${Money.fromPiasters(r.runningBalancePiasters).formatEgp()}',
                                      style: Theme.of(context).textTheme.labelSmall,
                                    ),
                                  ],
                                ),
                                if (staff?.isAdmin == true && r.entryType != 'reversal')
                                  IconButton(
                                    tooltip: 'عكس الحركة',
                                    onPressed: () => unawaited(_reverseEntry(r)),
                                    icon: AppIcons.build(
                                      AppIcons.arrowCounterClockwise,
                                      size: 16,
                                      color: tokens.warning,
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
