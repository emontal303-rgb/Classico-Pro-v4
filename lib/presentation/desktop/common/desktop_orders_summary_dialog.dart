import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/catalog/menu_category_catalog.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/presentation/desktop/common/desktop_order_line_tile.dart';
import 'package:flutter/material.dart';

export 'package:classico_pro/presentation/desktop/common/desktop_order_line_tile.dart';

/// Luxury modal showing every added order with its matching Menu category icon,
/// unit price, quantity pill, and highlighted total bar.
Future<void> showDesktopOrdersSummaryDialog({
  required BuildContext context,
  required String sourceLabel,
  required List<DesktopOrderLineVm> items,
  required int totalPiasters,
  ValueChanged<DesktopOrderLineVm>? onRemove,
}) {
  return showDialog<void>(
    context: context,
    builder: (BuildContext ctx) => _DesktopOrdersSummaryDialog(
      sourceLabel: sourceLabel,
      items: items,
      totalPiasters: totalPiasters,
      onRemove: onRemove,
    ),
  );
}

class _DesktopOrdersSummaryDialog extends StatefulWidget {
  const _DesktopOrdersSummaryDialog({
    required this.sourceLabel,
    required this.items,
    required this.totalPiasters,
    this.onRemove,
  });

  final String sourceLabel;
  final List<DesktopOrderLineVm> items;
  final int totalPiasters;
  final ValueChanged<DesktopOrderLineVm>? onRemove;

  @override
  State<_DesktopOrdersSummaryDialog> createState() =>
      _DesktopOrdersSummaryDialogState();
}

class _DesktopOrdersSummaryDialogState
    extends State<_DesktopOrdersSummaryDialog> {
  late List<DesktopOrderLineVm> _items;
  late int _total;

  @override
  void initState() {
    super.initState();
    _items = List<DesktopOrderLineVm>.from(widget.items);
    _total = widget.totalPiasters;
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final Color accentFg = tokens.isDark ? tokens.accent : tokens.accentStrong;
    final int totalUnits =
        _items.fold<int>(0, (int s, DesktopOrderLineVm i) => s + i.qty);

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 560),
        child: Container(
          padding: const EdgeInsetsDirectional.all(20),
          decoration: BoxDecoration(
            color: tokens.surfaceElevated,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: tokens.borderStrong),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: tokens.shadowSoft,
                blurRadius: 28,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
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
                        AppIcons.shoppingCart,
                        size: 21,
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
                          'طلبات ${widget.sourceLabel}',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '${_items.length} صنف · $totalUnits قطعة',
                          style: TextStyle(fontSize: 12, color: tokens.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'إغلاق',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(AppIcons.close),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (_items.isEmpty)
                Padding(
                  padding: const EdgeInsetsDirectional.symmetric(vertical: 28),
                  child: Column(
                    children: <Widget>[
                      AppIcons.build(
                        AppIcons.shoppingCart,
                        size: 36,
                        color: tokens.textMuted,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'لا توجد طلبات مسجلة حالياً.',
                        style: TextStyle(color: tokens.textSecondary),
                      ),
                    ],
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (BuildContext _, int i) =>
                        _buildItemCard(_items[i], i, tokens, accentFg),
                  ),
                ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: tokens.accentSoft,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: tokens.accent.withValues(alpha: 0.45)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text(
                      'إجمالي الطلبات',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: accentFg,
                      ),
                    ),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        Money.fromPiasters(_total).formatEgp(),
                        style: AppTypography.tabular(
                          TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: accentFg,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildItemCard(
    DesktopOrderLineVm item,
    int index,
    AppTokens tokens,
    Color accentFg,
  ) {
    final MenuCategoryDef cat = item.resolveCategory();
    final Color catColor = MenuCategoryCatalog.accentColor(tokens, cat.key);
    return Container(
      padding: const EdgeInsetsDirectional.all(10),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: catColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: AppIcons.build(cat.icon, size: 20, color: catColor),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(
                  '${cat.label} · ${Money.fromPiasters(item.unitPricePiasters).formatEgp()}',
                  style: TextStyle(fontSize: 11.5, color: tokens.textMuted),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: tokens.accentSoft,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                '×${item.qty}',
                style: AppTypography.tabular(
                  TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: accentFg),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              Money.fromPiasters(item.totalPiasters).formatEgp(),
              style: AppTypography.tabular(
                TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: accentFg),
              ),
            ),
          ),
          if (widget.onRemove != null) ...<Widget>[
            const SizedBox(width: 4),
            IconButton(
              tooltip: 'حذف الطلب',
              visualDensity: VisualDensity.compact,
              onPressed: () {
                widget.onRemove!(item);
                setState(() {
                  _items.removeAt(index);
                  _total -= item.totalPiasters;
                  if (_total < 0) _total = 0;
                });
              },
              icon: AppIcons.build(AppIcons.delete, size: 16, color: tokens.danger),
            ),
          ],
        ],
      ),
    );
  }
}