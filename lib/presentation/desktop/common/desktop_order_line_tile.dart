import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/catalog/menu_category_catalog.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:flutter/material.dart';

/// Shared view model for an order line shown in `ركن الطلبات` and the
/// `عرض الكل` modal across Desktop Gaming Rooms & Lounge POS.
class DesktopOrderLineVm {
  const DesktopOrderLineVm({
    required this.id,
    required this.name,
    required this.qty,
    required this.unitPricePiasters,
    required this.totalPiasters,
    this.categoryKey,
  });

  final String id;
  final String name;
  final int qty;
  final int unitPricePiasters;
  final int totalPiasters;
  final String? categoryKey;

  MenuCategoryDef resolveCategory() {
    final String key = (categoryKey != null && categoryKey!.isNotEmpty)
        ? categoryKey!
        : MenuCategoryCatalog.inferKeyFromName(name);
    return MenuCategoryCatalog.byKey(key);
  }
}

/// Sleek order item card rendered inside the `ركن الطلبات` side panel with
/// its matching Menu category icon, quantity pill, tabular price, and delete.
class DesktopOrderLineTile extends StatelessWidget {
  const DesktopOrderLineTile({
    super.key,
    required this.item,
    required this.onRemove,
  });

  final DesktopOrderLineVm item;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final MenuCategoryDef cat = item.resolveCategory();
    final Color catColor = MenuCategoryCatalog.accentColor(tokens, cat.key);

    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(8, 6, 4, 6),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: catColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(
              child: AppIcons.build(cat.icon, size: 16, color: catColor),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 12.2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  cat.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: tokens.textMuted, fontSize: 10.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: tokens.accentSoft,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                '×${item.qty}',
                style: AppTypography.tabular(
                  TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: tokens.isDark ? tokens.accent : tokens.accentStrong,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              Money.fromPiasters(item.totalPiasters).formatEgp(withCurrency: false),
              style: AppTypography.tabular(
                TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: tokens.textPrimary,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'حذف الطلب',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            onPressed: onRemove,
            icon: AppIcons.build(AppIcons.close, size: 14, color: tokens.danger),
          ),
        ],
      ),
    );
  }
}