import 'dart:math' as math;

import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/home/home_dashboard_controller.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

export 'package:classico_pro/presentation/desktop/home/desktop_home_top_items.dart';

/// Luxury `fl_chart` 7-day revenue bar chart matching Classico Pro `AppTokens`.
class DesktopHomeRevenueChartCard extends StatelessWidget {
  const DesktopHomeRevenueChartCard({super.key, required this.days});
  final List<HomeDayPoint> days;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = AppTokens.of(context);
    final Color accentFg = t.isDark ? t.accent : t.accentStrong;
    final int maxTotal = days.fold<int>(
      0,
      (int m, HomeDayPoint d) => math.max(m, d.totalPiasters),
    );
    final double maxY = maxTotal <= 0 ? 100.0 : (maxTotal / 100.0) * 1.25;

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
              AppIcons.build(AppIcons.chartBar, size: 19, color: accentFg),
              const SizedBox(width: 8),
              Text(
                'إيرادات آخر 7 أيام',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              _LegendDot(color: accentFg, label: 'أجهزة'),
              const SizedBox(width: 10),
              _LegendDot(color: t.info, label: 'صالة'),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 190,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: BarChart(
                BarChartData(
                  maxY: maxY,
                  gridData: FlGridData(
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (_) => FlLine(
                      color: t.borderSubtle,
                      strokeWidth: 1,
                      dashArray: const <int>[4, 4],
                    ),
                  ),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(),
                    rightTitles: const AxisTitles(),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 44,
                        getTitlesWidget: (double v, TitleMeta _) => Text(
                          v >= 1000
                              ? '${(v / 1000).toStringAsFixed(1)}k'
                              : v.toStringAsFixed(0),
                          style: AppTypography.tabular(
                            TextStyle(fontSize: 10.5, color: t.textMuted),
                          ),
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        getTitlesWidget: (double v, TitleMeta _) {
                          final int idx = v.toInt();
                          if (idx < 0 || idx >= days.length) {
                            return const SizedBox.shrink();
                          }
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              days[idx].label,
                              style: TextStyle(
                                fontSize: 11,
                                color: t.textSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barTouchData: BarTouchData(
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipColor: (_) => t.surfaceElevated,
                      getTooltipItem: (group, groupIndex, rod, rodIndex) {
                        final HomeDayPoint pt = days[group.x];
                        return BarTooltipItem(
                          '${pt.label}\n${Money.fromPiasters(pt.totalPiasters).formatEgp()}',
                          AppTypography.tabular(
                            TextStyle(
                              color: t.textPrimary,
                              fontWeight: FontWeight.w700,
                              fontSize: 11.5,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  barGroups: List<BarChartGroupData>.generate(
                    days.length,
                    (int i) {
                      final double ps = days[i].psPiasters / 100.0;
                      final double lg = days[i].loungePiasters / 100.0;
                      return BarChartGroupData(
                        x: i,
                        barRods: <BarChartRodData>[
                          BarChartRodData(
                            toY: ps + lg,
                            width: 18,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(6),
                            ),
                            rodStackItems: <BarChartRodStackItem>[
                              BarChartRodStackItem(0, ps, accentFg),
                              BarChartRodStackItem(ps, ps + lg, t.info),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(fontSize: 11.5, color: AppTokens.of(context).textSecondary)),
      ],
    );
  }
}

/// Payment channels card with proportional stacked bar & crisp tabular rows.
class DesktopHomePaymentCard extends StatelessWidget {
  const DesktopHomePaymentCard({super.key, required this.state});
  final HomeDashboardState state;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = AppTokens.of(context);
    final Color accentFg = t.isDark ? t.accent : t.accentStrong;
    final int cash = math.max(0, state.cashNetPiasters);
    final int insta = math.max(0, state.instapayNetPiasters);
    final int wallet = math.max(0, state.walletNetPiasters);
    final int credit = math.max(0, state.creditIssuedPiasters);
    final int sum = cash + insta + wallet + credit;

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
              AppIcons.build(AppIcons.wallet, size: 19, color: t.success),
              const SizedBox(width: 8),
              Text(
                'الحالة المالية اليوم حسب طرق الدفع',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              height: 10,
              child: sum <= 0
                  ? Container(color: t.surfaceElevated)
                  : Row(
                      children: <Widget>[
                        if (cash > 0) Expanded(flex: cash, child: Container(color: accentFg)),
                        if (insta > 0) Expanded(flex: insta, child: Container(color: t.info)),
                        if (wallet > 0) Expanded(flex: wallet, child: Container(color: t.purple)),
                        if (credit > 0) Expanded(flex: credit, child: Container(color: t.danger)),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 12),
          _PayRow(AppIcons.money, 'نقدي (الدرج)', state.cashNetPiasters, accentFg),
          const SizedBox(height: 6),
          _PayRow(AppIcons.bank, 'إنستاباي', state.instapayNetPiasters, t.info),
          const SizedBox(height: 6),
          _PayRow(AppIcons.wallet, 'محفظة كاش', state.walletNetPiasters, t.purple),
          const SizedBox(height: 6),
          _PayRow(AppIcons.creditCard, 'آجل مسجّل', state.creditIssuedPiasters, t.danger),
          Divider(color: t.borderSubtle, height: 16),
          _PayRow(
            AppIcons.coins,
            'إجمالي المحصّل اليوم',
            state.totalLiquidNetPiasters,
            t.success,
            bold: true,
          ),
        ],
      ),
    );
  }
}

class _PayRow extends StatelessWidget {
  const _PayRow(this.icon, this.label, this.piasters, this.color, {this.bold = false});
  final AppIcon icon;
  final String label;
  final int piasters;
  final Color color;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        AppIcons.build(icon, size: 15, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: bold ? 13 : 12.2,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Text(
            Money.fromPiasters(piasters).formatEgp(),
            style: AppTypography.tabular(
              TextStyle(
                fontSize: bold ? 14 : 12.6,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
        ),
      ],
    );
  }
}