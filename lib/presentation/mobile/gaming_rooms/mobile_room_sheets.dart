import 'dart:async';

import 'package:classico_pro/core/accounting/business_clock.dart';
import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/accounting/money_input_formatter.dart';
import 'package:classico_pro/core/accounting/room_pricing_calculator.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/gaming_rooms_controller.dart';
import 'package:classico_pro/core/printing/document_print_service.dart';
import 'package:classico_pro/core/printing/print_models.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/transfers/transfer_models.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/mobile/common/mobile_payment_split_fields.dart';
import 'package:classico_pro/presentation/mobile/theme/mobile_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> showMobileStartRoomSheet(
  BuildContext context,
  WidgetRef ref,
  GamingRoomVm room,
  List<DevicePricingTypeRow> pricingTypes,
) async {
  String? ptId = room.device.pricingTypeId;
  final TextEditingController rateCtrl = TextEditingController(
    text: Money.fromPiasters(
      room.device.hourlyRatePiasters,
    ).formatEgp(withCurrency: false),
  );
  final TextEditingController prepaidCtrl = TextEditingController(text: '60');
  bool prepaid = false;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (BuildContext ctx) => StatefulBuilder(
      builder: (BuildContext _, StateSetter setLocal) {
        final MobileDesignSystem ms = MobileDesignSystem.of(ctx);
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: EdgeInsetsDirectional.fromSTEB(
              16,
              12,
              16,
              16 + MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'بدء جلسة — ${room.device.name}',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: pricingTypes.any((p) => p.id == ptId)
                      ? ptId
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'نوع الجهاز / الفئة',
                  ),
                  items: pricingTypes
                      .map(
                        (DevicePricingTypeRow p) => DropdownMenuItem<String>(
                          value: p.id,
                          child: Text(
                            '${p.name} (${Money.fromPiasters(p.hourlyRatePiasters).formatEgp()})',
                          ),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (String? id) {
                    setLocal(() {
                      ptId = id;
                      final pt = pricingTypes.where((p) => p.id == id).firstOrNull;
                      if (pt != null) {
                        rateCtrl.text = Money.fromPiasters(
                          pt.hourlyRatePiasters,
                        ).formatEgp(withCurrency: false);
                      }
                    });
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: rateCtrl,
                  textDirection: TextDirection.ltr,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: const <MoneyTextInputFormatter>[
                    MoneyTextInputFormatter(),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'سعر الساعة (ج) — يمكنك التعديل يدوياً',
                  ),
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  value: prepaid,
                  contentPadding: EdgeInsetsDirectional.zero,
                  title: const Text('دفع مسبق (Prepaid)'),
                  onChanged: (bool? v) => setLocal(() => prepaid = v ?? false),
                ),
                if (prepaid)
                  TextField(
                    controller: prepaidCtrl,
                    textDirection: TextDirection.ltr,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'المدة بالدقائق'),
                  ),
                const SizedBox(height: 14),
                SizedBox(
                  height: ms.primaryActionHeight,
                  child: FilledButton(
                    onPressed: () async {
                      try {
                        final int rate = Money.parseEgp(rateCtrl.text).piasters;
                        await ref.read(gamingRoomsProvider.notifier).startSession(
                          deviceId: room.device.id,
                          pricingTypeId: ptId,
                          hourlyRatePiasters: rate,
                          prepaidMinutes: prepaid
                              ? (int.tryParse(prepaidCtrl.text) ?? 0)
                              : 0,
                        );
                        if (ctx.mounted) Navigator.of(ctx).pop();
                      } on Exception catch (e) {
                        ref.read(toastProvider.notifier).error('$e');
                      }
                    },
                    child: const Text('تشغيل الآن'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
  rateCtrl.dispose();
  prepaidCtrl.dispose();
}

Future<void> showMobileRoomOrdersSheet(
  BuildContext context,
  WidgetRef ref,
  GamingRoomVm room,
  List<MenuItemRow> menuItems,
) async {
  String search = '';
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (BuildContext ctx) => StatefulBuilder(
      builder: (BuildContext _, StateSetter setLocal) {
        final AppTokens tokens = AppTokens.of(ctx);
        final List<MenuItemRow> filtered = menuItems
            .where((m) => search.isEmpty || m.name.toLowerCase().contains(search))
            .take(30)
            .toList(growable: false);
        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.8,
            ),
            child: Padding(
              padding: const EdgeInsetsDirectional.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'إضافة طلب — ${room.device.name}',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    onChanged: (String v) =>
                        setLocal(() => search = v.trim().toLowerCase()),
                    decoration: const InputDecoration(
                      hintText: 'بحث عن صنف...',
                      prefixIcon: Icon(AppIcons.search, size: 18),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) =>
                          Divider(color: tokens.borderSubtle, height: 1),
                      itemBuilder: (BuildContext _, int i) {
                        final MenuItemRow item = filtered[i];
                        return ListTile(
                          minTileHeight: 52,
                          title: Text(item.name),
                          subtitle: Text(
                            Money.fromPiasters(item.salePricePiasters).formatEgp(),
                          ),
                          trailing: FilledButton.tonalIcon(
                            onPressed: () async {
                              await ref.read(gamingRoomsProvider.notifier).addOrder(
                                sessionId: room.runningSession!.id,
                                menuItem: item,
                                qty: 1,
                              );
                              ref
                                  .read(toastProvider.notifier)
                                  .success('أُضيف ${item.name}');
                            },
                            icon: AppIcons.build(AppIcons.add, size: 16),
                            label: const Text('إضافة'),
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
      },
    ),
  );
}

Future<void> showMobileRoomCheckoutSheet(
  BuildContext context,
  WidgetRef ref,
  GamingRoomVm room,
  List<CustomerRow> customers,
) async {
  final DateTime nowUtc = DateTime.now().toUtc();
  final RoomTimeSnapshot snap = room.snapshotAt(nowUtc);
  final int grandTotal = snap.timeCostPiasters + room.ordersTotalPiasters;
  final TextEditingController cashCtrl = TextEditingController();
  final TextEditingController instapayCtrl = TextEditingController();
  final TextEditingController walletCtrl = TextEditingController();
  final TextEditingController creditCtrl = TextEditingController();
  MobilePaymentMode mode = MobilePaymentMode.cash;
  String? customerId = customers.isNotEmpty ? customers.first.id : null;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (BuildContext ctx) => StatefulBuilder(
      builder: (BuildContext _, StateSetter setLocal) {
        final AppTokens tokens = AppTokens.of(ctx);
        final MobileDesignSystem ms = MobileDesignSystem.of(ctx);
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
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
                Text(
                  'محاسبة — ${room.device.name}',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  'الوقت: ${Money.fromPiasters(snap.timeCostPiasters).formatEgp()} · '
                  'الطلبات: ${Money.fromPiasters(room.ordersTotalPiasters).formatEgp()}',
                ),
                const SizedBox(height: 4),
                Text(
                  'الإجمالي: ${Money.fromPiasters(grandTotal).formatEgp()}',
                  style: Theme.of(ctx).textTheme.headlineSmall?.copyWith(
                    color: tokens.accent,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                MobilePaymentSplitFields(
                  totalPiasters: grandTotal,
                  mode: mode,
                  onModeChanged: (MobilePaymentMode m) => setLocal(() => mode = m),
                  customers: customers,
                  selectedCustomerId: customerId,
                  onCustomerChanged: (String? id) => setLocal(() => customerId = id),
                  cashController: cashCtrl,
                  instapayController: instapayCtrl,
                  walletController: walletCtrl,
                  creditController: creditCtrl,
                  onSplitChanged: () => setLocal(() {}),
                ),
                const SizedBox(height: 14),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          final StaffSession? staff =
                              ref.read(activeStaffSessionProvider);
                          final doc = ReceiptDocument(
                            businessName: staff?.businessName ?? 'Classico Pro',
                            title: 'فاتورة جلسة — ${room.device.name}',
                            referenceCode: room.runningSession!.id
                                .substring(0, 8)
                                .toUpperCase(),
                            issuedAtLocal: BusinessClock.toCairoWallTime(nowUtc),
                            cashierName: staff?.effectiveName ?? 'موظف',
                            timeDetailLabel: RoomPricingCalculator.formatDuration(
                              snap.usedSeconds,
                            ),
                            timeCostPiasters: snap.timeCostPiasters,
                            lines: room.orders
                                .map(
                                  (o) => ReceiptLineItem(
                                    name: o.itemNameSnapshot,
                                    qty: o.qty,
                                    unitPricePiasters: o.unitPricePiasters,
                                    totalPiasters: o.totalPiasters,
                                  ),
                                )
                                .toList(growable: false),
                            subtotalPiasters: grandTotal,
                            totalPiasters: grandTotal,
                            paymentMethodLabel: 'معاينة',
                          );
                          unawaited(
                            ref.read(documentPrintServiceProvider).printReceipt(doc),
                          );
                        },
                        icon: AppIcons.build(AppIcons.print, size: 18),
                        label: const Text('طباعة'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SizedBox(
                        height: ms.primaryActionHeight,
                        child: FilledButton(
                          onPressed: () async {
                            final PaymentSplit? split =
                                MobilePaymentSplitFields.tryBuildSplit(
                                  mode: mode,
                                  totalPiasters: grandTotal,
                                  cashController: cashCtrl,
                                  instapayController: instapayCtrl,
                                  walletController: walletCtrl,
                                  creditController: creditCtrl,
                                );
                            if (split == null) {
                              ref.read(toastProvider.notifier).error('قيم غير صالحة.');
                              return;
                            }
                            try {
                              await ref.read(gamingRoomsProvider.notifier).settleSession(
                                sessionId: room.runningSession!.id,
                                split: split,
                                customerId: split.creditPiasters > 0
                                    ? customerId
                                    : null,
                                nowUtc: nowUtc,
                              );
                              if (ctx.mounted) Navigator.of(ctx).pop();
                              ref.read(toastProvider.notifier).success('تم التحصيل.');
                            } on Exception catch (e) {
                              ref.read(toastProvider.notifier).error('$e');
                            }
                          },
                          child: const Text('تحصيل'),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
  cashCtrl.dispose();
  instapayCtrl.dispose();
  walletCtrl.dispose();
  creditCtrl.dispose();
}
