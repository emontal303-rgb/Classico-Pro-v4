import 'dart:math' as math;

import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/catalog/menu_category_catalog.dart';
import 'package:classico_pro/core/home/home_dashboard_controller.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:flutter/material.dart';

/// Top 5 selling items card with Menu category icons & proportional bars.
class DesktopHomeTopItemsCard extends StatelessWidget {
  const DesktopHomeTopItemsCard({super.key, required this.items});
  final List<HomeTopItem> items;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = AppTokens.of(context);
    final int maxRev = items.isEmpty ? 1 : math.max(1, items.first.revenuePiasters);

    return Container(
      padding: const EdgeInsetsDirectional.all(16),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: t.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              AppIcons.build(AppIcons.trophy, size: 19, color: t.warning),
              const SizedBox(width: 8),
              Text(
                'الأكثر مبيعاً (آخر 7 أيام)',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  'لا توجد مبيعات مسجلة خلال آخر 7 أيام.',
                  style: TextStyle(color: t.textMuted, fontSize: 12.5),
                ),
              ),
            )
          else
            for (final HomeTopItem item in items)
              Padding(
                padding: const EdgeInsetsDirectional.only(bottom: 10),
                child: Builder(
                  builder: (BuildContext _) {
                    final MenuCategoryDef cat = MenuCategoryCatalog.byKey(
                      MenuCategoryCatalog.inferKeyFromName(item.name),
                    );
                    final Color c = MenuCategoryCatalog.accentColor(t, cat.key);
                    return Row(
                      children: <Widget>[
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: c.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Center(
                            child: AppIcons.build(cat.icon, size: 15, color: c),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Expanded(
                                    child: Text(
                                      item.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${item.qty} قطعة',
                                    style: TextStyle(fontSize: 11, color: t.textMuted),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              LinearProgressIndicator(
                                value: (item.revenuePiasters / maxRev).clamp(0.05, 1.0),
                                minHeight: 5,
                                borderRadius: BorderRadius.circular(4),
                                backgroundColor: t.surfaceElevated,
                                color: c,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            Money.fromPiasters(item.revenuePiasters).formatEgp(),
                            style: AppTypography.tabular(
                              TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: t.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
        ],
      ),
    );
  }
}