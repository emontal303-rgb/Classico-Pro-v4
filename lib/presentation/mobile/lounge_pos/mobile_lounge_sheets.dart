import 'dart:async';

import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/lounge_pos_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/transfers/transfer_models.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/mobile/common/mobile_payment_split_fields.dart';
import 'package:classico_pro/presentation/mobile/theme/mobile_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Future<void> showMobileLoungeOrdersSheet(
  BuildContext context,
  WidgetRef ref,
  LoungeInvoiceVm vm,
  List<MenuItemRow> menuItems,
) async {
  String search = '';
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (BuildContext ctx) => StatefulBuilder(
      builder: (BuildContext _, StateSetter setLocal) {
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
                    'أصناف — ${vm.invoice.tableLabel}',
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
                    child: ListView.builder(
                      itemCount: filtered.length,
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
                              await ref.read(loungePosProvider.notifier).addItem(
                                invoiceId: vm.invoice.id,
                                menuItem: item,
                                qty: 1,
                              );
                              ref.read(toastProvider.notifier).success('أُضيف ${item.name}');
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

Future<void> showMobileLoungeCheckoutSheet(
  BuildContext context,
  WidgetRef ref,
  LoungeInvoiceVm vm,
  List<CustomerRow> customers,
) async {
  final int total = vm.totalPiasters;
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
                  'تحصيل — ${vm.invoice.tableLabel}',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  Money.fromPiasters(total).formatEgp(),
                  style: Theme.of(ctx).textTheme.headlineSmall?.copyWith(
                    color: tokens.accent,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                MobilePaymentSplitFields(
                  totalPiasters: total,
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
                SizedBox(
                  height: ms.primaryActionHeight,
                  child: FilledButton(
                    onPressed: () async {
                      final PaymentSplit? split =
                          MobilePaymentSplitFields.tryBuildSplit(
                            mode: mode,
                            totalPiasters: total,
                            cashController: cashCtrl,
                            instapayController: instapayCtrl,
                            walletController: walletCtrl,
                            creditController: creditCtrl,
                          );
                      if (split == null) return;
                      try {
                        await ref.read(loungePosProvider.notifier).settleInvoice(
                          invoiceId: vm.invoice.id,
                          split: split,
                          customerId: split.creditPiasters > 0 ? customerId : null,
                        );
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        ref.read(toastProvider.notifier).success('تم التحصيل.');
                      } on Exception catch (e) {
                        ref.read(toastProvider.notifier).error('$e');
                      }
                    },
                    child: const Text('تأكيد التحصيل'),
                  ),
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
