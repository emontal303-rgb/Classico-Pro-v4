import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:flutter/material.dart';

/// Desktop `ركن الطلبات` section inside the gaming room side panel matching
/// `docs/assets/devices_reference.jpg`.
class DesktopRoomOrdersCorner extends StatefulWidget {
  const DesktopRoomOrdersCorner({
    super.key,
    required this.running,
    required this.menuItems,
    required this.orders,
    required this.ordersTotalPiasters,
    required this.onAddOrder,
    required this.onRemoveOrder,
    required this.onShowAllOrders,
  });

  final bool running;
  final List<MenuItemRow> menuItems;
  final List<SessionOrderRow> orders;
  final int ordersTotalPiasters;
  final void Function(MenuItemRow item, int qty) onAddOrder;
  final ValueChanged<SessionOrderRow> onRemoveOrder;
  final VoidCallback onShowAllOrders;

  @override
  State<DesktopRoomOrdersCorner> createState() =>
      _DesktopRoomOrdersCornerState();
}

class _DesktopRoomOrdersCornerState extends State<DesktopRoomOrdersCorner> {
  MenuItemRow? _selectedMenuItem;
  int _orderQty = 1;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            AppIcons.build(AppIcons.shoppingCart, size: 17, color: tokens.textPrimary),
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
              onPressed: widget.running ? widget.onShowAllOrders : null,
              icon: AppIcons.build(AppIcons.listChecks, size: 14, color: tokens.info),
              label: const Text('عرض الكل', style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Autocomplete<MenuItemRow>(
          displayStringForOption: (MenuItemRow m) =>
              '${m.name} — ${Money.fromPiasters(m.salePricePiasters).formatEgp()}',
          optionsBuilder: (TextEditingValue text) {
            final String q = text.text.trim().toLowerCase();
            if (q.isEmpty) return widget.menuItems.take(25);
            return widget.menuItems.where(
              (MenuItemRow m) => m.name.toLowerCase().contains(q),
            );
          },
          onSelected: (MenuItemRow chosen) =>
              setState(() => _selectedMenuItem = chosen),
          fieldViewBuilder: (ctx, ctrl, focus, _) => TextField(
            controller: ctrl,
            focusNode: focus,
            enabled: widget.running,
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
              tooltip: 'إنقاص الكمية',
              visualDensity: VisualDensity.compact,
              onPressed: widget.running && _orderQty > 1
                  ? () => setState(() => _orderQty--)
                  : null,
              icon: AppIcons.build(AppIcons.remove, size: 14),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.symmetric(horizontal: 10),
              child: Text(
                '$_orderQty',
                style: AppTypography.tabular(
                  Theme.of(context).textTheme.titleMedium ??
                      const TextStyle(fontSize: 14),
                ),
              ),
            ),
            IconButton.outlined(
              tooltip: 'زيادة الكمية',
              visualDensity: VisualDensity.compact,
              onPressed: widget.running ? () => setState(() => _orderQty++) : null,
              icon: AppIcons.build(AppIcons.add, size: 14),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                onPressed: widget.running && _selectedMenuItem != null
                    ? () {
                        widget.onAddOrder(_selectedMenuItem!, _orderQty);
                        setState(() => _orderQty = 1);
                      }
                    : null,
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
            child: widget.orders.isEmpty
                ? Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsetsDirectional.all(12),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: tokens.accentSoft,
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: AppIcons.build(
                                AppIcons.shoppingCart,
                                size: 22,
                                color: tokens.isDark
                                    ? tokens.accent
                                    : tokens.accentStrong,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            widget.running
                                ? 'لا توجد طلبات مضافة'
                                : 'ابدأ الجلسة لإضافة طلبات',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                              color: tokens.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            widget.running
                                ? 'ابحث عن صنف أعلاه أو اضغط «عرض الكل»'
                                : 'اختر الفئة والسعر ثم اضغط «بدء»',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsetsDirectional.all(6),
                    itemCount: widget.orders.length,
                    separatorBuilder: (_, _) =>
                        Divider(color: tokens.borderSubtle, height: 6),
                    itemBuilder: (BuildContext _, int index) {
                      final SessionOrderRow o = widget.orders[index];
                      return Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              o.itemNameSnapshot,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: tokens.textPrimary),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${o.qty}',
                            style: AppTypography.tabular(
                              Theme.of(context).textTheme.labelSmall ??
                                  const TextStyle(fontSize: 12),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              Money.fromPiasters(
                                o.totalPiasters,
                              ).formatEgp(withCurrency: false),
                              style: AppTypography.tabular(
                                Theme.of(context).textTheme.labelMedium ??
                                    const TextStyle(fontSize: 12),
                              ).copyWith(color: tokens.textPrimary),
                            ),
                          ),
                          IconButton(
                            tooltip: 'حذف الطلب',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => widget.onRemoveOrder(o),
                            icon: AppIcons.build(
                              AppIcons.close,
                              size: 14,
                              color: tokens.danger,
                            ),
                          ),
                        ],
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
                Money.fromPiasters(widget.ordersTotalPiasters).formatEgp(),
                style: AppTypography.tabular(
                  Theme.of(context).textTheme.titleMedium ??
                      const TextStyle(fontSize: 15),
                ).copyWith(color: tokens.accent, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
