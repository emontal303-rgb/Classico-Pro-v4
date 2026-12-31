import 'dart:async';

import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/lounge_pos_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/queued_dialog_service.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/mobile/lounge_pos/mobile_lounge_sheets.dart';
import 'package:classico_pro/presentation/mobile/theme/mobile_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Touch-first Android Lounge POS screen (cards, quick takeaway, bottom sheets).
class MobileLoungeView extends ConsumerStatefulWidget {
  const MobileLoungeView({super.key});

  @override
  ConsumerState<MobileLoungeView> createState() => _MobileLoungeViewState();
}

class _MobileLoungeViewState extends ConsumerState<MobileLoungeView> {
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() => ref.read(loungePosProvider.notifier).refresh());
  }

  Future<void> _openTable() async {
    final LoungePosState st = ref.read(loungePosProvider);
    final String next = ref.read(loungePosProvider.notifier).suggestNextLabel();
    final String? label = await ref.read(queuedDialogProvider.notifier).showPrompt(
      title: 'فتح فاتورة / طاولة',
      message: 'اختر من المقترحات أو استخدم الترقيم التلقائي:',
      initialValue: next,
      suggestions: st.pastLabels,
    );
    if (label == null || !mounted) return;
    await ref.read(loungePosProvider.notifier).openInvoice(tableLabel: label);
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final MobileDesignSystem ms = MobileDesignSystem.of(context);
    final LoungePosState st = ref.watch(loungePosProvider);

    return RefreshIndicator(
      onRefresh: () => ref.read(loungePosProvider.notifier).refresh(),
      child: ListView(
        padding: EdgeInsetsDirectional.all(ms.screenPadding),
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: SizedBox(
                  height: ms.minTouchTarget,
                  child: FilledButton.icon(
                    onPressed: () => unawaited(_openTable()),
                    icon: AppIcons.build(AppIcons.add, size: 18, color: tokens.onAccent),
                    label: const Text('طاولة جديدة'),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: ms.minTouchTarget,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final String n = ref
                          .read(loungePosProvider.notifier)
                          .suggestNextLabel();
                      await ref.read(loungePosProvider.notifier).openInvoice(
                        tableLabel: 'تيك أواي — $n',
                      );
                    },
                    icon: AppIcons.build(AppIcons.shoppingCart, size: 18),
                    label: const Text('تيك أواي'),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (st.invoices.isEmpty)
            const Padding(
              padding: EdgeInsetsDirectional.symmetric(vertical: 48),
              child: Center(child: Text('لا توجد فواتير صالة مفتوحة.')),
            )
          else
            for (final LoungeInvoiceVm vm in st.invoices)
              Padding(
                padding: EdgeInsetsDirectional.only(bottom: ms.sectionGap - 2),
                child: Container(
                  padding: EdgeInsetsDirectional.all(ms.cardPadding),
                  decoration: BoxDecoration(
                    color: tokens.surface,
                    borderRadius: BorderRadius.circular(ms.cardRadius),
                    border: Border.all(color: tokens.borderSubtle),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              vm.invoice.tableLabel,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              Money.fromPiasters(vm.totalPiasters).formatEgp(),
                              style: AppTypography.tabular(
                                Theme.of(context).textTheme.titleMedium ??
                                    const TextStyle(fontSize: 16),
                              ).copyWith(
                                color: tokens.accent,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'حذف الفاتورة',
                            constraints: BoxConstraints(
                              minWidth: ms.minTouchTarget,
                              minHeight: ms.minTouchTarget,
                            ),
                            onPressed: () async {
                              final bool ok = await ref
                                  .read(queuedDialogProvider.notifier)
                                  .showConfirm(
                                    title: 'حذف فاتورة الصالة',
                                    message: 'هل تريد حذف «${vm.invoice.tableLabel}»؟',
                                    tone: DialogTone.danger,
                                    confirmLabel: 'حذف',
                                  );
                              if (!ok || !mounted) return;
                              try {
                                await ref
                                    .read(loungePosProvider.notifier)
                                    .deleteOpenInvoice(vm.invoice.id);
                                if (mounted) {
                                  ref
                                      .read(toastProvider.notifier)
                                      .success('تم حذف الفاتورة.');
                                }
                              } on Exception catch (e) {
                                if (mounted) {
                                  ref.read(toastProvider.notifier).error('$e');
                                }
                              }
                            },
                            icon: AppIcons.build(
                              AppIcons.delete,
                              size: 20,
                              color: tokens.danger,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${vm.items.length} أصناف',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: SizedBox(
                              height: ms.minTouchTarget,
                              child: OutlinedButton(
                                onPressed: () => unawaited(
                                  showMobileLoungeOrdersSheet(
                                    context,
                                    ref,
                                    vm,
                                    st.menuItems,
                                  ),
                                ),
                                child: const Text('+ صنف'),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: SizedBox(
                              height: ms.minTouchTarget,
                              child: FilledButton(
                                onPressed: () => unawaited(
                                  showMobileLoungeCheckoutSheet(
                                    context,
                                    ref,
                                    vm,
                                    st.customers,
                                  ),
                                ),
                                child: const Text('سداد'),
                              ),
                            ),
                          ),
                          if (st.runningSessions.isNotEmpty) ...<Widget>[
                            const SizedBox(width: 8),
                            SizedBox(
                              height: ms.minTouchTarget,
                              child: Semantics(
                                label: 'ترحيل الفاتورة إلى جهاز نشط',
                                button: true,
                                child: OutlinedButton(
                                  onPressed: () =>
                                      _showTransferRoomSheet(vm.invoice.id, st.runningSessions),
                                  child: Tooltip(
                                    message: 'ترحيل إلى جهاز نشط',
                                    child: AppIcons.build(AppIcons.transfer, size: 18),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Future<void> _showTransferRoomSheet(
    String invoiceId,
    List<SessionRow> running,
  ) async {
    final SessionRow? target = await showModalBottomSheet<SessionRow>(
      context: context,
      builder: (BuildContext ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsetsDirectional.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'اختر الجهاز النشط للترحيل إليه',
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
              const SizedBox(height: 10),
              for (final SessionRow s in running)
                ListTile(
                  leading: AppIcons.build(AppIcons.monitoringActive, size: 20),
                  title: Text(s.gamingDeviceName),
                  onTap: () => Navigator.of(ctx).pop(s),
                ),
            ],
          ),
        ),
      ),
    );
    if (target == null || !mounted) return;
    try {
      await ref.read(loungePosProvider.notifier).transferToRoom(
        invoiceId: invoiceId,
        targetSessionId: target.id,
      );
      if (mounted) {
        ref.read(toastProvider.notifier).success(
          'رُحّلت إلى ${target.gamingDeviceName}',
        );
      }
    } on Exception catch (e) {
      if (mounted) ref.read(toastProvider.notifier).error('$e');
    }
  }
}
