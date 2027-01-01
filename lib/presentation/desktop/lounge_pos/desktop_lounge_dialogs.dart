import 'dart:async';

import 'package:classico_pro/core/accounting/business_clock.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/lounge_pos_controller.dart';
import 'package:classico_pro/core/printing/print_models.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/settings/identity_pricing_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/transfers/transfer_models.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/desktop/common/desktop_checkout_breakdown.dart';
import 'package:classico_pro/presentation/desktop/common/desktop_payment_split_fields.dart';
import 'package:classico_pro/presentation/desktop/common/desktop_receipt_preview_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Checkout modal for Desktop Lounge POS with full itemized breakdown,
/// live thermal print preview (`58mm`/`80mm` + logo), kitchen bon preview,
/// and dedicated red-Cancel + Collect bottom action row.
class DesktopLoungeCheckoutDialog extends ConsumerStatefulWidget {
  const DesktopLoungeCheckoutDialog({
    super.key,
    required this.invoice,
    required this.customers,
  });

  final LoungeInvoiceVm invoice;
  final List<CustomerRow> customers;

  @override
  ConsumerState<DesktopLoungeCheckoutDialog> createState() =>
      _DesktopLoungeCheckoutDialogState();
}

class _DesktopLoungeCheckoutDialogState
    extends ConsumerState<DesktopLoungeCheckoutDialog> {
  final TextEditingController _cashCtrl = TextEditingController();
  final TextEditingController _instapayCtrl = TextEditingController();
  final TextEditingController _walletCtrl = TextEditingController();
  final TextEditingController _creditCtrl = TextEditingController();
  PaymentModeOption _mode = PaymentModeOption.cash;
  String? _selectedCustomerId;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.customers.isNotEmpty) {
      _selectedCustomerId = widget.customers.first.id;
    }
  }

  @override
  void dispose() {
    _cashCtrl.dispose();
    _instapayCtrl.dispose();
    _walletCtrl.dispose();
    _creditCtrl.dispose();
    super.dispose();
  }

  List<ReceiptLineItem> _orderLines() => widget.invoice.items
      .map(
        (LoungeInvoiceItemRow i) => ReceiptLineItem(
          name: i.itemNameSnapshot,
          qty: i.qty,
          unitPricePiasters: i.unitPricePiasters,
          totalPiasters: i.totalPiasters,
        ),
      )
      .toList(growable: false);

  String _activeBusinessName() {
    final String custom = ref.read(identityPricingProvider).businessName.trim();
    if (custom.isNotEmpty) return custom;
    return ref.read(activeStaffSessionProvider)?.businessName ?? 'Classico Pro';
  }

  ReceiptDocument _buildReceipt(String methodLabel) {
    final StaffSession? staff = ref.read(activeStaffSessionProvider);
    final int total = widget.invoice.totalPiasters;
    return ReceiptDocument(
      businessName: _activeBusinessName(),
      title: 'فاتورة صالة — ${widget.invoice.invoice.tableLabel}',
      referenceCode: widget.invoice.invoice.id.substring(0, 8).toUpperCase(),
      issuedAtLocal: BusinessClock.toCairoWallTime(DateTime.now().toUtc()),
      cashierName: staff?.effectiveName ?? 'موظف',
      lines: _orderLines(),
      subtotalPiasters: total,
      totalPiasters: total,
      paymentMethodLabel: methodLabel,
    );
  }

  Future<void> _settle() async {
    final int total = widget.invoice.totalPiasters;
    final PaymentSplit? split = DesktopPaymentSplitFields.tryBuildSplit(
      mode: _mode,
      totalPiasters: total,
      cashController: _cashCtrl,
      instapayController: _instapayCtrl,
      walletController: _walletCtrl,
      creditController: _creditCtrl,
    );
    if (split == null) {
      ref.read(toastProvider.notifier).error('قيم الدفع المختلط غير صالحة.');
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(loungePosProvider.notifier).settleInvoice(
        invoiceId: widget.invoice.invoice.id,
        split: split,
        customerId: split.creditPiasters > 0 ? _selectedCustomerId : null,
      );
      if (!mounted) return;
      ref.read(toastProvider.notifier).success(
        'تم تحصيل فاتورة الصالة وترحيل القيد.',
      );
      Navigator.of(context).pop();
    } on Exception catch (e) {
      if (mounted) ref.read(toastProvider.notifier).error('$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final int total = widget.invoice.totalPiasters;

    return AlertDialog(
      backgroundColor: tokens.surfaceElevated,
      titlePadding: const EdgeInsetsDirectional.fromSTEB(24, 20, 24, 12),
      contentPadding: const EdgeInsetsDirectional.fromSTEB(24, 4, 24, 16),
      title: Row(
        children: <Widget>[
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: tokens.infoSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: AppIcons.build(
                AppIcons.loungeActive,
                size: 22,
                color: tokens.info,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'محاسبة — ${widget.invoice.invoice.tableLabel}',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  'تحصيل فاتورة الصالة وترحيل القيد',
                  style: TextStyle(fontSize: 12, color: tokens.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 550,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              DesktopCheckoutBreakdown(
                orders: _orderLines(),
                ordersTotalPiasters: total,
                grandTotalPiasters: total,
                accentColor: tokens.info,
                accentSoftColor: tokens.infoSoft,
              ),
              const SizedBox(height: 14),
              DesktopPaymentSplitFields(
                totalPiasters: total,
                mode: _mode,
                onModeChanged: (PaymentModeOption m) =>
                    setState(() => _mode = m),
                customers: widget.customers,
                selectedCustomerId: _selectedCustomerId,
                onCustomerChanged: (String? id) =>
                    setState(() => _selectedCustomerId = id),
                cashController: _cashCtrl,
                instapayController: _instapayCtrl,
                walletController: _walletCtrl,
                creditController: _creditCtrl,
                onSplitChanged: () => setState(() {}),
              ),
              const SizedBox(height: 14),
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => unawaited(
                        showDesktopReceiptPreviewDialog(
                          context: context,
                          ref: ref,
                          doc: _buildReceipt('مسودة معاينة'),
                        ),
                      ),
                      icon: AppIcons.build(AppIcons.print, size: 16),
                      label: const Text('معاينة وطباعة الفاتورة'),
                    ),
                  ),
                  if (widget.invoice.items.isNotEmpty) ...<Widget>[
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          final StaffSession? staff = ref.read(
                            activeStaffSessionProvider,
                          );
                          final bon = KitchenBonDocument(
                            businessName: _activeBusinessName(),
                            sourceLabel: widget.invoice.invoice.tableLabel,
                            issuedAtLocal: BusinessClock.toCairoWallTime(
                              DateTime.now().toUtc(),
                            ),
                            cashierName: staff?.effectiveName ?? 'موظف',
                            lines: _orderLines(),
                          );
                          unawaited(
                            showDesktopKitchenBonPreviewDialog(
                              context: context,
                              ref: ref,
                              bon: bon,
                            ),
                          );
                        },
                        icon: AppIcons.build(AppIcons.listChecks, size: 16),
                        label: const Text('بون مطبخ'),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              Divider(height: 1, color: tokens.borderSubtle),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: SizedBox(
                      height: 44,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: tokens.danger,
                          side: BorderSide(
                            color: tokens.danger.withValues(alpha: 0.65),
                          ),
                          backgroundColor: tokens.dangerSoft,
                        ),
                        onPressed: _busy
                            ? null
                            : () => Navigator.of(context).pop(),
                        icon: AppIcons.build(
                          AppIcons.close,
                          size: 16,
                          color: tokens.danger,
                        ),
                        label: const Text(
                          'إلغاء',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: SizedBox(
                      height: 44,
                      child: FilledButton.icon(
                        onPressed: _busy ? null : () => unawaited(_settle()),
                        icon: AppIcons.build(
                          AppIcons.archiveBox,
                          size: 18,
                          color: tokens.onAccent,
                        ),
                        label: Text(
                          _busy ? 'جاري التحصيل...' : 'تحصيل وأرشفة',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showDesktopTransferLoungeToRoomDialog({
  required BuildContext context,
  required WidgetRef ref,
  required LoungeInvoiceVm invoice,
  required List<SessionRow> runningSessions,
}) async {
  if (runningSessions.isEmpty) {
    ref.read(toastProvider.notifier).warning('لا توجد أجهزة نشطة للترحيل إليها.');
    return;
  }
  String targetSessionId = runningSessions.first.id;
  await showDialog<void>(
    context: context,
    builder: (BuildContext ctx) => StatefulBuilder(
      builder: (BuildContext _, StateSetter setLocal) => AlertDialog(
        title: Text('ترحيل ${invoice.invoice.tableLabel} إلى جهاز نشط'),
        content: DropdownButtonFormField<String>(
          initialValue: targetSessionId,
          decoration: const InputDecoration(labelText: 'اختر الجهاز النشط'),
          items: runningSessions
              .map(
                (SessionRow s) => DropdownMenuItem<String>(
                  value: s.id,
                  child: Text(s.gamingDeviceName),
                ),
              )
              .toList(growable: false),
          onChanged: (String? v) {
            if (v != null) setLocal(() => targetSessionId = v);
          },
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () async {
              try {
                await ref.read(loungePosProvider.notifier).transferToRoom(
                  invoiceId: invoice.invoice.id,
                  targetSessionId: targetSessionId,
                );
                if (ctx.mounted) Navigator.of(ctx).pop();
                ref.read(toastProvider.notifier).success(
                  'تم ترحيل الطلبات مع حفظ الأسعار.',
                );
              } on Exception catch (e) {
                ref.read(toastProvider.notifier).error('$e');
              }
            },
            child: const Text('ترحيل للجهاز'),
          ),
        ],
      ),
    ),
  );
}
