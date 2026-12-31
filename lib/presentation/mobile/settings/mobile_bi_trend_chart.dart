import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/settings/analytics_models.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

/// Touch-friendly Mobile trend line chart with interactive tooltips.
class MobileBiTrendChart extends StatelessWidget {
  const MobileBiTrendChart({
    super.key,
    required this.items,
    required this.primaryColor,
    this.secondaryColor,
    this.interval = 3,
  });

  final List<BiLabeledValue> items;
  final Color primaryColor;
  final Color? secondaryColor;
  final double interval;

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
        lineTouchData: LineTouchData(
          enabled: true,
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => tokens.surfaceElevated,
            tooltipBorder: BorderSide(color: tokens.borderStrong),
            getTooltipItems: (List<LineBarSpot> spots) => spots.map((LineBarSpot s) {
              final int i = s.x.round();
              if (i < 0 || i >= items.length) return null;
              return LineTooltipItem(
                '${items[i].label} · ${Money.fromPiasters(s.y.round()).formatEgp()}',
                AppTypography.tabular(
                  TextStyle(
                    color: s.bar.color ?? tokens.textPrimary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              );
            }).toList(growable: false),
          ),
        ),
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
              reservedSize: 44,
              getTitlesWidget: (double v, TitleMeta meta) => SideTitleWidget(
                meta: meta,
                child: Text(
                  (v / 100).toStringAsFixed(0),
                  style: AppTypography.tabular(
                    TextStyle(fontSize: 10.5, color: tokens.textMuted),
                  ),
                ),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              interval: interval,
              getTitlesWidget: (double v, TitleMeta meta) {
                final int i = v.toInt();
                if (i < 0 || i >= items.length) return const SizedBox.shrink();
                return SideTitleWidget(
                  meta: meta,
                  child: Text(
                    items[i].label,
                    style: TextStyle(fontSize: 10.5, color: tokens.textMuted),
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
          if (secondaryColor != null)
            LineChartBarData(
              spots: <FlSpot>[
                for (int i = 0; i < items.length; i++)
                  FlSpot(i.toDouble(), items[i].secondaryPiasters.toDouble()),
              ],
              isCurved: true,
              color: secondaryColor!,
              barWidth: 2.2,
              dotData: const FlDotData(show: false),
            ),
        ],
      ),
    );
  }
}
