import 'dart:async';

import 'package:classico_pro/core/accounting/business_clock.dart';
import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/lounge_pos_controller.dart';
import 'package:classico_pro/core/printing/bw_pdf_builder.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/queued_dialog_service.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/desktop/common/desktop_data_grid.dart';
import 'package:classico_pro/presentation/desktop/common/desktop_resizable_split.dart';
import 'package:classico_pro/presentation/desktop/lounge_pos/desktop_lounge_side_panel.dart';
import 'package:classico_pro/presentation/desktop/theme/desktop_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Windows Desktop Lounge POS split workspace (open tables `DesktopDataGrid` +
/// smart auto-numbered opener + quick takeaway + side order/checkout panel).
class DesktopLoungeView extends ConsumerStatefulWidget {
  const DesktopLoungeView({super.key});

  @override
  ConsumerState<DesktopLoungeView> createState() => _DesktopLoungeViewState();
}

class _DesktopLoungeViewState extends ConsumerState<DesktopLoungeView> {
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() => ref.read(loungePosProvider.notifier).refresh());
  }

  Future<void> _openNewTable() async {
    final LoungePosState st = ref.read(loungePosProvider);
    final String suggested = ref.read(loungePosProvider.notifier).suggestNextLabel();
    final String? label = await ref.read(queuedDialogProvider.notifier).showPrompt(
      title: 'فتح فاتورة صالة / طاولة',
      message: 'اختر اسماً من المقترحات أو استخدم الترقيم التلقائي:',
      initialValue: suggested,
      suggestions: st.pastLabels,
      validator: (String v) => v.trim().isEmpty ? 'الاسم مطلوب' : null,
    );
    if (label == null || !mounted) return;
    await ref.read(loungePosProvider.notifier).openInvoice(tableLabel: label);
  }

  Future<void> _openQuickTakeaway() async {
    final String next = ref.read(loungePosProvider.notifier).suggestNextLabel();
    await ref.read(loungePosProvider.notifier).openInvoice(
      tableLabel: 'تيك أواي — $next',
    );
    if (mounted) {
      ref.read(toastProvider.notifier).info('تم فتح فاتورة كاشير سريع.');
    }
  }

  Future<void> _deleteInvoice(LoungeInvoiceVm vm) async {
    final bool ok = await ref.read(queuedDialogProvider.notifier).showConfirm(
      title: 'حذف فاتورة مفتوحة',
      message: 'سيتم حذف "${vm.invoice.tableLabel}" وتوثيق العملية في سجل التدقيق.',
      tone: DialogTone.danger,
      confirmLabel: 'حذف',
    );
    if (!ok || !mounted) return;
    try {
      await ref.read(loungePosProvider.notifier).deleteOpenInvoice(vm.invoice.id);
    } on Exception catch (e) {
      if (mounted) ref.read(toastProvider.notifier).error('$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final DesktopDesignSystem ds = DesktopDesignSystem.of(context);
    final LoungePosState st = ref.watch(loungePosProvider);
    final LoungeInvoiceVm? selected = st.selectedInvoice;

    return Padding(
      padding: EdgeInsetsDirectional.all(ds.panelPadding),
      child: DesktopResizableSplit(
        main: Container(
              decoration: BoxDecoration(
                color: tokens.surface,
                borderRadius: BorderRadius.circular(ds.cardRadius + 2),
                border: Border.all(color: tokens.borderSubtle),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(ds.cardRadius + 1),
                      ),
                      child: DesktopDataGrid(
                        minWidth: 520,
                        columns: const <DesktopGridColumn>[
                          DesktopGridColumn(label: 'اسم الفاتورة / الطاولة', flex: 3),
                          DesktopGridColumn(label: 'وقت الإنشاء', flex: 2),
                          DesktopGridColumn(label: 'عدد الأصناف', flex: 1),
                          DesktopGridColumn(label: 'قيمة الطلبات', flex: 2),
                          DesktopGridColumn(label: '', fixedWidth: 44),
                        ],
                        rows: st.invoices
                            .map((LoungeInvoiceVm vm) {
                              final bool isSel =
                                  vm.invoice.id == selected?.invoice.id;
                              return DesktopGridRow(
                                key: ValueKey<String>(vm.invoice.id),
                                selected: isSel,
                                backgroundColor:
                                    isSel ? tokens.infoSoft : tokens.surface,
                                leadingAccentColor: isSel ? tokens.info : null,
                                onTap: () => ref
                                    .read(loungePosProvider.notifier)
                                    .selectInvoice(vm.invoice.id),
                                cells: <Widget>[
                                  Text(
                                    vm.invoice.tableLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                  Directionality(
                                    textDirection: TextDirection.ltr,
                                    child: Text(
                                      BwPdfBuilder.formatTimestamp(
                                        BusinessClock.toCairoWallTime(
                                          vm.invoice.createdAt,
                                        ),
                                      ),
                                      style: AppTypography.tabular(
                                        Theme.of(context).textTheme.bodySmall ??
                                            const TextStyle(fontSize: 12),
                                      ),
                                    ),
                                  ),
                                  Text('${vm.items.length}'),
                                  Directionality(
                                    textDirection: TextDirection.ltr,
                                    child: Text(
                                      Money.fromPiasters(
                                        vm.totalPiasters,
                                      ).formatEgp(),
                                      style: AppTypography.tabular(
                                        Theme.of(context).textTheme.bodyMedium ??
                                            const TextStyle(fontSize: 13),
                                      ).copyWith(
                                        color: tokens.accent,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'حذف الفاتورة',
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () => unawaited(_deleteInvoice(vm)),
                                    icon: AppIcons.build(
                                      AppIcons.close,
                                      size: 16,
                                      color: tokens.danger,
                                    ),
                                  ),
                                ],
                              );
                            })
                            .toList(growable: false),
                        emptyChild: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              AppIcons.build(
                                AppIcons.loungeRegular,
                                size: 44,
                                color: tokens.textMuted,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'لا توجد فواتير صالة مفتوحة حالياً.',
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(color: tokens.textSecondary),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.surfaceHeader,
                      borderRadius: BorderRadius.vertical(
                        bottom: Radius.circular(ds.cardRadius + 1),
                      ),
                      border: Border(top: BorderSide(color: tokens.borderSubtle)),
                    ),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        FilledButton.icon(
                          onPressed: () => unawaited(_openNewTable()),
                          icon: AppIcons.build(
                            AppIcons.add,
                            size: 16,
                            color: tokens.onAccent,
                          ),
                          label: const Text('فتح فاتورة / طاولة'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => unawaited(_openQuickTakeaway()),
                          icon: AppIcons.build(AppIcons.shoppingCart, size: 16),
                          label: const Text('كاشير سريع (تيك أواي)'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        sidePanel: DesktopLoungeSidePanel(state: st, selected: selected),
      ),
    );
  }
}
