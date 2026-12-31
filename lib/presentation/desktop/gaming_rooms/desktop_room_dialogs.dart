import 'dart:async';

import 'package:classico_pro/core/accounting/business_clock.dart';
import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/accounting/room_pricing_calculator.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/gaming_rooms_controller.dart';
import 'package:classico_pro/core/printing/document_print_service.dart';
import 'package:classico_pro/core/printing/print_models.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/transfers/transfer_models.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/desktop/common/desktop_payment_split_fields.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Checkout modal for Desktop Gaming Rooms (time + orders breakdown, split
/// payment, B&W thermal receipt print, kitchen bon, and credit customer transfer).
class DesktopRoomCheckoutDialog extends ConsumerStatefulWidget {
  const DesktopRoomCheckoutDialog({
    super.key,
    required this.room,
    required this.customers,
    required this.onSettled,
  });

  final GamingRoomVm room;
  final List<CustomerRow> customers;
  final VoidCallback onSettled;

  @override
  ConsumerState<DesktopRoomCheckoutDialog> createState() =>
      _DesktopRoomCheckoutDialogState();
}

class _DesktopRoomCheckoutDialogState
    extends ConsumerState<DesktopRoomCheckoutDialog> {
  final TextEditingController _cashCtrl = TextEditingController();
  final TextEditingController _instapayCtrl = TextEditingController();
  final TextEditingController _walletCtrl = TextEditingController();
  final TextEditingController _creditCtrl = TextEditingController();
  late final DateTime _frozenNowUtc;
  PaymentModeOption _mode = PaymentModeOption.cash;
  String? _selectedCustomerId;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _frozenNowUtc = DateTime.now().toUtc();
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

  ReceiptDocument _buildReceipt(RoomTimeSnapshot snap, String paymentLabel) {
    final StaffSession? staff = ref.read(activeStaffSessionProvider);
    final SessionRow s = widget.room.runningSession!;
    final int ordersTotal = widget.room.ordersTotalPiasters;
    return ReceiptDocument(
      businessName: staff?.businessName ?? 'Classico Pro',
      title: 'فاتورة جلسة — ${widget.room.device.name}',
      referenceCode: s.id.substring(0, 8).toUpperCase(),
      issuedAtLocal: BusinessClock.toCairoWallTime(_frozenNowUtc),
      cashierName: staff?.effectiveName ?? 'موظف',
      timeDetailLabel:
          'وقت اللعب (${RoomPricingCalculator.formatDuration(snap.usedSeconds)})',
      timeCostPiasters: snap.timeCostPiasters,
      lines: widget.room.orders
          .map(
            (SessionOrderRow o) => ReceiptLineItem(
              name: o.itemNameSnapshot,
              qty: o.qty,
              unitPricePiasters: o.unitPricePiasters,
              totalPiasters: o.totalPiasters,
            ),
          )
          .toList(growable: false),
      subtotalPiasters: snap.timeCostPiasters + ordersTotal,
      totalPiasters: snap.timeCostPiasters + ordersTotal,
      paymentMethodLabel: paymentLabel,
    );
  }

  Future<void> _settle(RoomTimeSnapshot snap) async {
    final int grandTotal = snap.timeCostPiasters + widget.room.ordersTotalPiasters;
    final PaymentSplit? split = DesktopPaymentSplitFields.tryBuildSplit(
      mode: _mode,
      totalPiasters: grandTotal,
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
      await ref.read(gamingRoomsProvider.notifier).settleSession(
        sessionId: widget.room.runningSession!.id,
        split: split,
        customerId: split.creditPiasters > 0 ? _selectedCustomerId : null,
        nowUtc: _frozenNowUtc,
      );
      if (!mounted) return;
      ref.read(toastProvider.notifier).success('تم تحصيل الفاتورة وترحيل القيد.');
      widget.onSettled();
      Navigator.of(context).pop();
    } on Exception catch (e) {
      if (mounted) {
        ref.read(toastProvider.notifier).error('$e');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final RoomTimeSnapshot snap = widget.room.snapshotAt(_frozenNowUtc);
    final int ordersTotal = widget.room.ordersTotalPiasters;
    final int grandTotal = snap.timeCostPiasters + ordersTotal;

    final Color accentFg = tokens.isDark ? tokens.accent : tokens.accentStrong;
    return AlertDialog(
      backgroundColor: tokens.surfaceElevated,
      titlePadding: const EdgeInsetsDirectional.fromSTEB(24, 22, 24, 12),
      contentPadding: const EdgeInsetsDirectional.fromSTEB(24, 6, 24, 18),
      title: Row(
        children: <Widget>[
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: tokens.accentSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: AppIcons.build(AppIcons.gamepadActive, size: 22, color: accentFg),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'محاسبة — ${widget.room.device.name}',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  'إغلاق الجلسة وترحيل القيد المحاسبي',
                  style: TextStyle(fontSize: 12, color: tokens.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Container(
                padding: const EdgeInsetsDirectional.all(14),
                decoration: BoxDecoration(
                  color: tokens.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: tokens.borderSubtle),
                ),
                child: Column(
                  children: <Widget>[
                    _BreakdownRow(
                      label:
                          'الوقت المنقضي (${RoomPricingCalculator.formatDuration(snap.usedSeconds)})',
                      value: Money.fromPiasters(snap.timeCostPiasters).formatEgp(),
                    ),
                    _BreakdownRow(
                      label: 'إجمالي الطلبات (${widget.room.orders.length})',
                      value: Money.fromPiasters(ordersTotal).formatEgp(),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsetsDirectional.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.accentSoft,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: accentFg.withValues(alpha: 0.35)),
                      ),
                      child: _BreakdownRow(
                        label: 'الإجمالي النهائي',
                        value: Money.fromPiasters(grandTotal).formatEgp(),
                        highlight: true,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              DesktopPaymentSplitFields(
                totalPiasters: grandTotal,
                mode: _mode,
                onModeChanged: (PaymentModeOption m) => setState(() => _mode = m),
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
            ],
          ),
        ),
      ),
      actions: <Widget>[
        OutlinedButton.icon(
          onPressed: () {
            final doc = _buildReceipt(snap, 'مسودة معاينة');
            unawaited(ref.read(documentPrintServiceProvider).printReceipt(doc));
          },
          icon: AppIcons.build(AppIcons.print, size: 16),
          label: const Text('طباعة الفاتورة'),
        ),
        if (widget.room.orders.isNotEmpty)
          OutlinedButton(
            onPressed: () {
              final StaffSession? staff = ref.read(activeStaffSessionProvider);
              final bon = KitchenBonDocument(
                businessName: staff?.businessName ?? 'Classico Pro',
                sourceLabel: widget.room.device.name,
                issuedAtLocal: BusinessClock.toCairoWallTime(_frozenNowUtc),
                cashierName: staff?.effectiveName ?? 'موظف',
                lines: widget.room.orders
                    .map(
                      (SessionOrderRow o) => ReceiptLineItem(
                        name: o.itemNameSnapshot,
                        qty: o.qty,
                        unitPricePiasters: o.unitPricePiasters,
                        totalPiasters: o.totalPiasters,
                      ),
                    )
                    .toList(growable: false),
              );
              unawaited(ref.read(documentPrintServiceProvider).printKitchenBon(bon));
            },
            child: const Text('بون مطبخ'),
          ),
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: _busy ? null : () => unawaited(_settle(snap)),
          child: const Text('تحصيل وأرشفة'),
        ),
      ],
    );
  }
}

class _BreakdownRow extends StatelessWidget {
  const _BreakdownRow({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(vertical: 4),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: highlight
                  ? Theme.of(context).textTheme.titleMedium
                  : Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              value,
              style: AppTypography.tabular(
                (highlight
                        ? Theme.of(context).textTheme.titleLarge
                        : Theme.of(context).textTheme.bodyMedium) ??
                    const TextStyle(fontSize: 14),
              ).copyWith(
                color: highlight ? tokens.accent : tokens.textPrimary,
                fontWeight: highlight ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
