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
import 'package:classico_pro/core/ui_services/queued_dialog_service.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MobileCustomerProfileSheet extends ConsumerStatefulWidget {
  const MobileCustomerProfileSheet({super.key, required this.customerId});
  final String customerId;

  @override
  ConsumerState<MobileCustomerProfileSheet> createState() =>
      _MobileCustomerProfileSheetState();
}

class _MobileCustomerProfileSheetState
    extends ConsumerState<MobileCustomerProfileSheet> {
  final TextEditingController _payCtrl = TextEditingController();
  List<CustomerLedgerRow> _ledger = <CustomerLedgerRow>[];
  String _method = 'cash';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _payCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final List<CustomerLedgerRow> rows = await ref
        .read(customersProvider.notifier)
        .loadLedger(widget.customerId);
    if (mounted) {
      setState(() {
        _ledger = rows;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final CustomersState st = ref.watch(customersProvider);
    final StaffSession? staff = ref.watch(activeStaffSessionProvider);
    final CustomerRow? customer = st.customers
        .where((c) => c.id == widget.customerId)
        .firstOrNull;
    if (customer == null) return const SizedBox.shrink();

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.88,
        ),
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            16,
            14,
            16,
            16 + MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(customer.name, style: Theme.of(context).textTheme.titleLarge),
                        Text(
                          'الرصيد: ${Money.fromPiasters(customer.balancePiasters).formatEgp()}',
                          style: TextStyle(
                            color: customer.balancePiasters > 0
                                ? tokens.danger
                                : tokens.success,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'واتساب',
                    onPressed: () {
                      final String msg = CustomersController.buildWhatsAppReminder(
                        businessName: staff?.businessName ?? 'Classico Pro',
                        customer: customer,
                      );
                      unawaited(Clipboard.setData(ClipboardData(text: msg)));
                      ref.read(toastProvider.notifier).success('تم نسخ التذكير.');
                    },
                    icon: AppIcons.build(AppIcons.whatsapp, size: 22, color: tokens.success),
                  ),
                  IconButton(
                    tooltip: 'طباعة PDF',
                    onPressed: () async {
                      final CustomerStatementDocument doc = await ref
                          .read(customersProvider.notifier)
                          .buildStatementDocument(customer);
                      await ref
                          .read(documentPrintServiceProvider)
                          .printCustomerStatement(doc);
                    },
                    icon: AppIcons.build(AppIcons.print, size: 22, color: tokens.accent),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _payCtrl,
                      textDirection: TextDirection.ltr,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'مبلغ السداد (ج)', isDense: true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 105,
                    child: DropdownButtonFormField<String>(
                      initialValue: _method,
                      isDense: true,
                      items: const <DropdownMenuItem<String>>[
                        DropdownMenuItem<String>(value: 'cash', child: Text('كاش')),
                        DropdownMenuItem<String>(value: 'instapay', child: Text('إنستاباي')),
                        DropdownMenuItem<String>(value: 'wallet', child: Text('محفظة')),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _method = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 6),
                  FilledButton(
                    onPressed: () async {
                      try {
                        await ref.read(customersProvider.notifier).recordPayment(
                          customerId: customer.id,
                          amountPiasters: Money.parseEgp(_payCtrl.text).piasters,
                          method: _method,
                        );
                        _payCtrl.clear();
                        await _load();
                      } on Exception catch (e) {
                        if (mounted) ref.read(toastProvider.notifier).error('$e');
                      }
                    },
                    child: const Text('سداد'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _ledger.isEmpty
                    ? const Center(child: Text('لا توجد حركات.'))
                    : ListView.separated(
                        itemCount: _ledger.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (BuildContext _, int i) {
                          final r = _ledger[i];
                          return ListTile(
                            dense: true,
                            title: Text(
                              '${CustomersController.entryTypeLabelAr(r.entryType)} — ${r.description}',
                            ),
                            subtitle: Text(
                              BwPdfBuilder.formatTimestamp(
                                BusinessClock.toCairoWallTime(r.postedAt),
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Text(
                                  Money.fromPiasters(r.amountPiasters).formatEgp(),
                                  style: TextStyle(
                                    color: r.amountPiasters < 0
                                        ? tokens.success
                                        : tokens.danger,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (staff?.isAdmin == true && r.entryType != 'reversal')
                                  IconButton(
                                    onPressed: () async {
                                      final String? reason = await ref
                                          .read(queuedDialogProvider.notifier)
                                          .showPrompt(
                                            title: 'عكس الحركة',
                                            message: 'سبب العكس:',
                                            initialValue: 'تصحيح',
                                          );
                                      if (reason == null || !mounted) return;
                                      await ref
                                          .read(customersProvider.notifier)
                                          .reversePaymentEntry(
                                            entry: r,
                                            reason: reason,
                                          );
                                      await _load();
                                    },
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
