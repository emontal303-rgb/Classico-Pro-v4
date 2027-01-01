import 'dart:async';

import 'package:classico_pro/core/accounting/business_clock.dart';
import 'package:classico_pro/core/accounting/room_pricing_calculator.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/gaming_rooms_controller.dart';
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

/// Checkout modal for Desktop Gaming Rooms with full itemized breakdown,
/// split payment, live thermal print preview (`58mm`/`80mm` + logo),
/// kitchen bon preview, and dedicated red-Cancel + Collect bottom action row.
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

  List<ReceiptLineItem> _orderLines() => widget.room.orders
      .map(
        (SessionOrderRow o) => ReceiptLineItem(
          name: o.itemNameSnapshot,
          qty: o.qty,
          unitPricePiasters: o.unitPricePiasters,
          totalPiasters: o.totalPiasters,
        ),
      )
      .toList(growable: false);

  String _activeBusinessName() {
    final String custom = ref.read(identityPricingProvider).businessName.trim();
    if (custom.isNotEmpty) return custom;
    return ref.read(activeStaffSessionProvider)?.businessName ?? 'Classico Pro';
  }

  ReceiptDocument _buildReceipt(RoomTimeSnapshot snap, String paymentLabel) {
    final StaffSession? staff = ref.read(activeStaffSessionProvider);
    final SessionRow s = widget.room.runningSession!;
    final int ordersTotal = widget.room.ordersTotalPiasters;
    return ReceiptDocument(
      businessName: _activeBusinessName(),
      title: 'فاتورة جلسة — ${widget.room.device.name}',
      referenceCode: s.id.substring(0, 8).toUpperCase(),
      issuedAtLocal: BusinessClock.toCairoWallTime(_frozenNowUtc),
      cashierName: staff?.effectiveName ?? 'موظف',
      timeDetailLabel:
          'وقت اللعب (${RoomPricingCalculator.formatDuration(snap.usedSeconds)})',
      timeCostPiasters: snap.timeCostPiasters,
      lines: _orderLines(),
      subtotalPiasters: snap.timeCostPiasters + ordersTotal,
      totalPiasters: snap.timeCostPiasters + ordersTotal,
      paymentMethodLabel: paymentLabel,
    );
  }

  Future<void> _settle(RoomTimeSnapshot snap) async {
    final int grandTotal =
        snap.timeCostPiasters + widget.room.ordersTotalPiasters;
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
      if (mounted) ref.read(toastProvider.notifier).error('$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final RoomTimeSnapshot snap = widget.room.snapshotAt(_frozenNowUtc);
    final SessionRow s = widget.room.runningSession!;
    final int ordersTotal = widget.room.ordersTotalPiasters;
    final int grandTotal = snap.timeCostPiasters + ordersTotal;
    final Color accentFg = tokens.isDark ? tokens.accent : tokens.accentStrong;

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
              color: tokens.accentSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: AppIcons.build(
                AppIcons.gamepadActive,
                size: 22,
                color: accentFg,
              ),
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
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              DesktopCheckoutBreakdown(
                deviceName: s.pricingTypeName.isNotEmpty
                    ? '${widget.room.device.name} · ${s.pricingTypeName}'
                    : widget.room.device.name,
                durationLabel: RoomPricingCalculator.formatDuration(
                  snap.usedSeconds,
                ),
                hourlyRatePiasters: s.hourlyRatePiasters,
                timeCostPiasters: snap.timeCostPiasters,
                orders: _orderLines(),
                ordersTotalPiasters: ordersTotal,
                grandTotalPiasters: grandTotal,
                accentColor: accentFg,
                accentSoftColor: tokens.accentSoft,
              ),
              const SizedBox(height: 14),
              DesktopPaymentSplitFields(
                totalPiasters: grandTotal,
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
              // Secondary print & kitchen bon tools row
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => unawaited(
                        showDesktopReceiptPreviewDialog(
                          context: context,
                          ref: ref,
                          doc: _buildReceipt(snap, 'مسودة معاينة'),
                        ),
                      ),
                      icon: AppIcons.build(AppIcons.print, size: 16),
                      label: const Text('معاينة وطباعة الفاتورة'),
                    ),
                  ),
                  if (widget.room.orders.isNotEmpty) ...<Widget>[
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          final StaffSession? staff = ref.read(
                            activeStaffSessionProvider,
                          );
                          final bon = KitchenBonDocument(
                            businessName: _activeBusinessName(),
                            sourceLabel: widget.room.device.name,
                            issuedAtLocal: BusinessClock.toCairoWallTime(
                              _frozenNowUtc,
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
              // Dedicated Primary Row: Red Cancel + Collect & Archive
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
                        onPressed: _busy ? null : () => unawaited(_settle(snap)),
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
