import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/settings/analytics_models.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/presentation/desktop/settings/desktop_bi_chart_cards.dart';
import 'package:flutter/material.dart';

/// Extended BI Analytics charts:
/// 10. Daily PlayStation vs Lounge revenue (last 14 days)
/// 11. Per-device / room revenue & session count
/// 12. Sales by weekday (السبت → الجمعة) with best-day badge
/// 13. Menu item profit margin (sale price vs BOM cost)
class DesktopBiExtraCharts extends StatelessWidget {
  const DesktopBiExtraCharts({super.key, required this.snap});
  final BiAnalyticsSnapshot snap;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final String? bestDay = snap.bestWeekdayLabel;
    final Color accentFg = tokens.isDark ? tokens.accent : tokens.accentStrong;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SizedBox(height: 12),
        BiChartCard(
          title: '10. مبيعات الأجهزة مقابل مبيعات الصالة (آخر 14 يوماً)',
          trailing: Wrap(
            spacing: 12,
            children: <Widget>[
              _LegendDot(label: 'الأجهزة', color: accentFg),
              _LegendDot(label: 'الصالة', color: tokens.purple),
            ],
          ),
          child: BiAreaChart(
            items: snap.psVsLounge14d,
            primaryColor: accentFg,
            secondaryColor: tokens.purple,
            showSecondary: true,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: BiChartCard(
                title: '11. أداء كل جهاز / غرفة (الإيرادات)',
                child: BiBarChart(
                  items: snap.deviceUsage,
                  primaryColor: tokens.info,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: BiChartCard(
                title: '12. مبيعات أيام الأسبوع (السبت ← الجمعة)',
                trailing: bestDay == null
                    ? null
                    : Container(
                        padding: const EdgeInsetsDirectional.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.successSoft,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          'الأفضل: $bestDay',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: tokens.success,
                          ),
                        ),
                      ),
                child: BiBarChart(
                  items: snap.weekdaySales,
                  primaryColor: tokens.success,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        BiChartCard(
          title: '13. هامش ربح الأصناف (سعر البيع مقابل تكلفة الوصفة BOM)',
          height: 250,
          child: snap.itemMargins.isEmpty
              ? Center(
                  child: Text(
                    'أضف أسعار بيع ووصفات BOM للأصناف لعرض هوامش الربح.',
                    style: TextStyle(color: tokens.textMuted),
                  ),
                )
              : ListView.separated(
                  itemCount: snap.itemMargins.length,
                  separatorBuilder: (BuildContext _, int _) =>
                      Divider(color: tokens.borderSubtle, height: 1),
                  itemBuilder: (BuildContext _, int i) {
                    final BiLabeledValue item = snap.itemMargins[i];
                    final int price = item.primaryPiasters;
                    final int cost = item.secondaryPiasters;
                    final int profit = price - cost;
                    final double pct = price > 0 ? (profit / price) * 100 : 0;
                    final Color tone = profit >= 0 ? tokens.success : tokens.danger;
                    return Padding(
                      padding: const EdgeInsetsDirectional.symmetric(vertical: 6),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              item.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                            ),
                          ),
                          Text(
                            'بيع: ${Money.fromPiasters(price).formatEgp()}',
                            style: AppTypography.tabular(
                              TextStyle(fontSize: 12, color: tokens.textSecondary),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            'تكلفة: ${Money.fromPiasters(cost).formatEgp()}',
                            style: AppTypography.tabular(
                              TextStyle(fontSize: 12, color: tokens.textMuted),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Container(
                            padding: const EdgeInsetsDirectional.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: tone.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              '${pct.toStringAsFixed(0)}%',
                              style: AppTypography.tabular(
                                TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: tone,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color)),
      ],
    );
  }
}
