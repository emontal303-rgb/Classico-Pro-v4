import 'dart:async';

import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/lounge_pos_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/presentation/desktop/common/desktop_orders_summary_dialog.dart';
import 'package:classico_pro/presentation/desktop/lounge_pos/desktop_lounge_dialogs.dart';
import 'package:classico_pro/presentation/desktop/theme/desktop_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Right/end side panel for Desktop Lounge POS (checkout, transfer to active
/// room, item search, qty stepper, order lines, and total).
class DesktopLoungeSidePanel extends ConsumerStatefulWidget {
  const DesktopLoungeSidePanel({
    super.key,
    required this.state,
    required this.selected,
  });

  final LoungePosState state;
  final LoungeInvoiceVm? selected;

  @override
  ConsumerState<DesktopLoungeSidePanel> createState() =>
      _DesktopLoungeSidePanelState();
}

class _DesktopLoungeSidePanelState
    extends ConsumerState<DesktopLoungeSidePanel> {
  MenuItemRow? _selectedItem;
  int _qty = 1;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final DesktopDesignSystem ds = DesktopDesignSystem.of(context);
    final LoungeInvoiceVm? selected = widget.selected;

    return Container(
      padding: EdgeInsetsDirectional.all(ds.panelPadding),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(ds.cardRadius + 2),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: selected == null
          ? Center(
              child: Text(
                'افتح أو اختر فاتورة لإضافة طلبات',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: tokens.textSecondary,
                ),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        selected.invoice.tableLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    AppIcons.build(
                      AppIcons.loungeActive,
                      size: 20,
                      color: tokens.accent,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: tokens.success,
                    foregroundColor: tokens.canvas,
                    minimumSize: const Size.fromHeight(44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                    textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  onPressed: () => unawaited(
                    showDialog<void>(
                      context: context,
                      builder: (BuildContext _) => DesktopLoungeCheckoutDialog(
                        invoice: selected,
                        customers: widget.state.customers,
                      ),
                    ),
                  ),
                  icon: AppIcons.build(
                    AppIcons.wallet,
                    size: 18,
                    color: tokens.canvas,
                  ),
                  label: const Text('سداد وإنهاء الفاتورة'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: tokens.purpleSoft,
                    foregroundColor: tokens.purple,
                    side: BorderSide(color: tokens.purple.withValues(alpha: 0.45)),
                    minimumSize: const Size.fromHeight(40),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                    textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  onPressed: () => unawaited(
                    showDesktopTransferLoungeToRoomDialog(
                      context: context,
                      ref: ref,
                      invoice: selected,
                      runningSessions: widget.state.runningSessions,
                    ),
                  ),
                  icon: AppIcons.build(AppIcons.transfer, size: 17, color: tokens.purple),
                  label: const Text('ترحيل إلى جهاز نشط'),
                ),
                const SizedBox(height: 12),
                Divider(color: tokens.borderSubtle),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    AppIcons.build(
                      AppIcons.shoppingCart,
                      size: 17,
                      color: tokens.textPrimary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'ركن الطلبات',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    const SizedBox(width: 6),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        backgroundColor: tokens.infoSoft,
                        foregroundColor: tokens.info,
                        padding: const EdgeInsetsDirectional.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                      ),
                      onPressed: () => unawaited(
                        showDesktopOrdersSummaryDialog(
                          context: context,
                          sourceLabel: selected.invoice.tableLabel,
                          totalPiasters: selected.totalPiasters,
                          items: selected.items
                              .map(
                                (LoungeInvoiceItemRow l) => DesktopOrderLineVm(
                                  id: l.id,
                                  name: l.itemNameSnapshot,
                                  qty: l.qty,
                                  unitPricePiasters: l.unitPricePiasters,
                                  totalPiasters: l.totalPiasters,
                                ),
                              )
                              .toList(growable: false),
                          onRemove: (DesktopOrderLineVm vm) => unawaited(
                            ref.read(loungePosProvider.notifier).removeItem(
                              invoiceId: selected.invoice.id,
                              itemId: vm.id,
                            ),
                          ),
                        ),
                      ),
                      icon: AppIcons.build(
                        AppIcons.listChecks,
                        size: 14,
                        color: tokens.info,
                      ),
                      label: const Text('عرض الكل', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Autocomplete<MenuItemRow>(
                  displayStringForOption: (MenuItemRow m) =>
                      '${m.name} — ${Money.fromPiasters(m.salePricePiasters).formatEgp()}',
                  optionsBuilder: (TextEditingValue v) {
                    final String q = v.text.trim().toLowerCase();
                    if (q.isEmpty) return widget.state.menuItems.take(25);
                    return widget.state.menuItems.where(
                      (MenuItemRow m) => m.name.toLowerCase().contains(q),
                    );
                  },
                  onSelected: (MenuItemRow m) => setState(() => _selectedItem = m),
                  fieldViewBuilder: (ctx, ctrl, focus, _) => TextField(
                    controller: ctrl,
                    focusNode: focus,
                    decoration: const InputDecoration(
                      hintText: 'بحث عن صنف...',
                      isDense: true,
                      prefixIcon: Icon(AppIcons.search, size: 18),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    IconButton.outlined(
                      visualDensity: VisualDensity.compact,
                      onPressed: _qty > 1 ? () => setState(() => _qty--) : null,
                      icon: AppIcons.build(AppIcons.remove, size: 14),
                    ),
                    Padding(
                      padding: const EdgeInsetsDirectional.symmetric(horizontal: 10),
                      child: Text('$_qty'),
                    ),
                    IconButton.outlined(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _qty++),
                      icon: AppIcons.build(AppIcons.add, size: 14),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        onPressed: _selectedItem == null
                            ? null
                            : () async {
                                await ref.read(loungePosProvider.notifier).addItem(
                                  invoiceId: selected.invoice.id,
                                  menuItem: _selectedItem!,
                                  qty: _qty,
                                );
                                if (mounted) setState(() => _qty = 1);
                              },
                        child: const Text('إضافة'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: tokens.surfaceElevated,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: tokens.borderSubtle),
                    ),
                    child: selected.items.isEmpty
                        ? Center(
                            child: Text(
                              'لا توجد أصناف مضافة',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsetsDirectional.all(6),
                            itemCount: selected.items.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 6),
                            itemBuilder: (BuildContext _, int i) {
                              final LoungeInvoiceItemRow line = selected.items[i];
                              return DesktopOrderLineTile(
                                item: DesktopOrderLineVm(
                                  id: line.id,
                                  name: line.itemNameSnapshot,
                                  qty: line.qty,
                                  unitPricePiasters: line.unitPricePiasters,
                                  totalPiasters: line.totalPiasters,
                                ),
                                onRemove: () => unawaited(
                                  ref
                                      .read(loungePosProvider.notifier)
                                      .removeItem(
                                        invoiceId: selected.invoice.id,
                                        itemId: line.id,
                                      ),
                                ),
                              );
                            },
                          ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    Text(
                      'إجمالي الطلبات:',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: tokens.accent,
                      ),
                    ),
                    const Spacer(),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        Money.fromPiasters(selected.totalPiasters).formatEgp(),
                        style: AppTypography.tabular(
                          Theme.of(context).textTheme.titleMedium ??
                              const TextStyle(fontSize: 15),
                        ).copyWith(
                          color: tokens.accent,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}
