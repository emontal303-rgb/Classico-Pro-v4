import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/settings/analytics_service.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

export 'package:classico_pro/presentation/desktop/settings/desktop_bi_kpi_tiles.dart';

/// Shared theme-reactive `fl_chart` cards used exclusively by Desktop BI.
class BiChartCard extends StatelessWidget {
  const BiChartCard({
    super.key,
    required this.title,
    this.trailing,
    required this.child,
    this.height = 240,
  });

  final String title;
  final Widget? trailing;
  final Widget child;
  final double height;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    return Container(
      padding: const EdgeInsetsDirectional.all(14),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Text(
                title,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(height: height, child: child),
        ],
      ),
    );
  }
}

class BiBarChart extends StatelessWidget {
  const BiBarChart({
    super.key,
    required this.items,
    required this.primaryColor,
    this.secondaryColor,
    this.showSecondary = false,
  });

  final List<BiLabeledValue> items;
  final Color primaryColor;
  final Color? secondaryColor;
  final bool showSecondary;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    if (items.isEmpty) {
      return Center(
        child: Text(
          'لا توجد بيانات كافية بعد.',
          style: TextStyle(color: tokens.textMuted),
        ),
      );
    }
    return BarChart(
      BarChartData(
        gridData: FlGridData(
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) =>
              FlLine(color: tokens.borderSubtle, strokeWidth: 0.7),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 48,
              getTitlesWidget: (double v, TitleMeta meta) => SideTitleWidget(
                meta: meta,
                child: Text(
                  (v / 100).toStringAsFixed(0),
                  style: AppTypography.tabular(
                    TextStyle(fontSize: 11.5, color: tokens.textMuted),
                  ),
                ),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              getTitlesWidget: (double v, TitleMeta meta) {
                final int i = v.toInt();
                if (i < 0 || i >= items.length) return const SizedBox.shrink();
                return SideTitleWidget(
                  meta: meta,
                  child: Text(
                    items[i].label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: tokens.textSecondary),
                  ),
                );
              },
            ),
          ),
        ),
        barGroups: List<BarChartGroupData>.generate(items.length, (int i) {
          final BiLabeledValue e = items[i];
          return BarChartGroupData(
            x: i,
            barRods: <BarChartRodData>[
              BarChartRodData(
                toY: e.primaryPiasters.toDouble(),
                color: e.primaryPiasters < 0 ? tokens.danger : primaryColor,
                width: showSecondary ? 10 : 16,
                borderRadius: BorderRadius.circular(4),
              ),
              if (showSecondary && secondaryColor != null)
                BarChartRodData(
                  toY: e.secondaryPiasters.toDouble(),
                  color: e.secondaryPiasters < 0 ? tokens.danger : secondaryColor!,
                  width: 10,
                  borderRadius: BorderRadius.circular(4),
                ),
            ],
          );
        }),
      ),
    );
  }
}

class BiAreaChart extends StatelessWidget {
  const BiAreaChart({
    super.key,
    required this.items,
    required this.primaryColor,
    this.secondaryColor,
    this.showSecondary = false,
  });

  final List<BiLabeledValue> items;
  final Color primaryColor;
  final Color? secondaryColor;
  final bool showSecondary;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    if (items.isEmpty) {
      return Center(
        child: Text(
          'لا توجد بيانات كافية بعد.',
          style: TextStyle(color: tokens.textMuted),
        ),
      );
    }
    return LineChart(
      LineChartData(
        gridData: FlGridData(
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) =>
              FlLine(color: tokens.borderSubtle, strokeWidth: 0.7),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 48,
              getTitlesWidget: (double v, TitleMeta meta) => SideTitleWidget(
                meta: meta,
                child: Text(
                  (v / 100).toStringAsFixed(0),
                  style: AppTypography.tabular(
                    TextStyle(fontSize: 11.5, color: tokens.textMuted),
                  ),
                ),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 26,
              interval: items.length > 10 ? 3 : 1,
              getTitlesWidget: (double v, TitleMeta meta) {
                final int i = v.toInt();
                if (i < 0 || i >= items.length) return const SizedBox.shrink();
                return SideTitleWidget(
                  meta: meta,
                  child: Text(
                    items[i].label,
                    style: TextStyle(fontSize: 11.5, color: tokens.textMuted),
                  ),
                );
              },
            ),
          ),
        ),
        lineBarsData: <LineChartBarData>[
          LineChartBarData(
            spots: <FlSpot>[
              for (int i = 0; i < items.length; i++)
                FlSpot(i.toDouble(), items[i].primaryPiasters.toDouble()),
            ],
            isCurved: true,
            color: primaryColor,
            barWidth: 2.5,
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(
              show: true,
              color: primaryColor.withValues(alpha: 0.16),
            ),
          ),
          if (showSecondary && secondaryColor != null)
            LineChartBarData(
              spots: <FlSpot>[
                for (int i = 0; i < items.length; i++)
                  FlSpot(i.toDouble(), items[i].secondaryPiasters.toDouble()),
              ],
              isCurved: true,
              color: secondaryColor!,
              barWidth: 2.2,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(
                show: true,
                color: secondaryColor!.withValues(alpha: 0.12),
              ),
            ),
        ],
      ),
    );
  }
}

class BiDonutChart extends StatelessWidget {
  const BiDonutChart({super.key, required this.items, required this.palette});

  final List<BiLabeledValue> items;
  final List<Color> palette;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final int total = items.fold<int>(
      0,
      (int s, BiLabeledValue e) => s + e.primaryPiasters.clamp(0, 1 << 40),
    );
    if (total <= 0) {
      return Center(
        child: Text(
          'لا توجد بيانات كافية بعد.',
          style: TextStyle(color: tokens.textMuted),
        ),
      );
    }
    return Row(
      children: <Widget>[
        Expanded(
          child: PieChart(
            PieChartData(
              sectionsSpace: 2,
              centerSpaceRadius: 36,
              sections: List<PieChartSectionData>.generate(items.length, (int i) {
                final BiLabeledValue e = items[i];
                if (e.primaryPiasters <= 0) {
                  return PieChartSectionData(
                    value: 0,
                    color: palette[i % palette.length],
                    radius: 0,
                    showTitle: false,
                  );
                }
                final double pct = (e.primaryPiasters / total) * 100;
                return PieChartSectionData(
                  value: e.primaryPiasters.toDouble(),
                  color: palette[i % palette.length],
                  radius: 44,
                  title: '${pct.toStringAsFixed(0)}%',
                  titleStyle: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: tokens.onAccent,
                  ),
                );
              }),
            ),
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 176,
          child: SingleChildScrollView(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: List<Widget>.generate(items.length, (int i) {
                final BiLabeledValue e = items[i];
                return Padding(
                  padding: const EdgeInsetsDirectional.symmetric(vertical: 3),
                  child: Row(
                    children: <Widget>[
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: palette[i % palette.length],
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          e.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          Money.fromPiasters(e.primaryPiasters).formatEgp(),
                          style: AppTypography.tabular(
                            const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ),
          ),
        ),
      ],
    );
  }
}
