import 'dart:math' as math;

import 'package:classico_pro/app/app_routes.dart';
import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/home/home_dashboard_controller.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/presentation/mobile/theme/mobile_tokens.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Touch-first Android `الرئيسية` executive dashboard (`>= 48dp` targets,
/// `0%` imports from `desktop/`).
class MobileHomeView extends ConsumerStatefulWidget {
  const MobileHomeView({super.key});

  @override
  ConsumerState<MobileHomeView> createState() => _MobileHomeViewState();
}

class _MobileHomeViewState extends ConsumerState<MobileHomeView> {
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() => ref.read(homeDashboardProvider.notifier).refresh());
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens t = AppTokens.of(context);
    final MobileDesignSystem ms = MobileDesignSystem.of(context);
    final HomeDashboardState s = ref.watch(homeDashboardProvider);
    final StaffSession? staff = ref.watch(activeStaffSessionProvider);
    final Color accentFg = t.isDark ? t.accent : t.accentStrong;
    final int maxDay = s.last7Days.fold<int>(
      0,
      (int m, HomeDayPoint d) => math.max(m, d.totalPiasters),
    );

    return RefreshIndicator(
      onRefresh: () => ref.read(homeDashboardProvider.notifier).refresh(),
      child: ListView(
        padding: EdgeInsetsDirectional.all(ms.screenPadding),
        children: <Widget>[
          Container(
            padding: const EdgeInsetsDirectional.all(14),
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(ms.cardRadius),
              border: Border.all(color: t.borderSubtle),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'مرحباً، ${staff?.effectiveName ?? 'المدير'}',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  staff?.businessName ?? 'Classico Pro',
                  style: TextStyle(fontSize: 12.5, color: t.textSecondary),
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: FilledButton.icon(
                          onPressed: () => context.go(AppRoutes.monitoring),
                          icon: AppIcons.build(AppIcons.monitoringActive, size: 17, color: t.onAccent),
                          label: const Text('الأجهزة'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: OutlinedButton.icon(
                          onPressed: () => context.go(AppRoutes.lounge),
                          icon: AppIcons.build(AppIcons.loungeRegular, size: 17),
                          label: const Text('الصالة'),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              _MobileKpi('إيرادات اليوم', Money.fromPiasters(s.todayRevenuePiasters).formatEgp(), accentFg, t.accentSoft),
              const SizedBox(width: 8),
              _MobileKpi('صافي الربح', Money.fromPiasters(s.todayNetProfitPiasters).formatEgp(), s.todayNetProfitPiasters >= 0 ? t.success : t.danger, s.todayNetProfitPiasters >= 0 ? t.successSoft : t.dangerSoft),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              _MobileKpi('أجهزة نشطة', '${s.runningDevices} / ${s.totalDevices}', t.info, t.infoSoft),
              const SizedBox(width: 8),
              _MobileKpi('فواتير الصالة', '${s.openLoungeCount} (${Money.fromPiasters(s.openLoungeTotalPiasters).formatEgp(withCurrency: false)})', t.purple, t.purpleSoft),
            ],
          ),
          const SizedBox(height: 10),
          // Payment Methods Split
          Container(
            padding: const EdgeInsetsDirectional.all(14),
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(ms.cardRadius),
              border: Border.all(color: t.borderSubtle),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text('الحالة المالية اليوم', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                _PayLine('نقدي (الدرج)', s.cashNetPiasters, accentFg),
                _PayLine('إنستاباي', s.instapayNetPiasters, t.info),
                _PayLine('محفظة كاش', s.walletNetPiasters, t.purple),
                _PayLine('آجل مسجّل', s.creditIssuedPiasters, t.danger),
                Divider(color: t.borderSubtle, height: 14),
                _PayLine('إجمالي المحصّل', s.totalLiquidNetPiasters, t.success, bold: true),
              ],
            ),
          ),
          const SizedBox(height: 10),
          // Compact 7-day chart
          Container(
            padding: const EdgeInsetsDirectional.all(14),
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(ms.cardRadius),
              border: Border.all(color: t.borderSubtle),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text('إيرادات آخر 7 أيام', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                SizedBox(
                  height: 150,
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: BarChart(
                      BarChartData(
                        maxY: maxDay <= 0 ? 100.0 : (maxDay / 100.0) * 1.25,
                        gridData: const FlGridData(show: false),
                        borderData: FlBorderData(show: false),
                        titlesData: FlTitlesData(
                          topTitles: const AxisTitles(),
                          rightTitles: const AxisTitles(),
                          leftTitles: const AxisTitles(),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              getTitlesWidget: (double v, TitleMeta _) {
                                final int idx = v.toInt();
                                if (idx < 0 || idx >= s.last7Days.length) return const SizedBox.shrink();
                                return Text(s.last7Days[idx].label, style: TextStyle(fontSize: 10.5, color: t.textSecondary));
                              },
                            ),
                          ),
                        ),
                        barGroups: List<BarChartGroupData>.generate(
                          s.last7Days.length,
                          (int i) => BarChartGroupData(
                            x: i,
                            barRods: <BarChartRodData>[
                              BarChartRodData(
                                toY: s.last7Days[i].totalPiasters / 100.0,
                                width: 14,
                                color: accentFg,
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (s.lowStockCount > 0) ...<Widget>[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsetsDirectional.all(12),
              decoration: BoxDecoration(
                color: t.warningSoft,
                borderRadius: BorderRadius.circular(ms.cardRadius),
                border: Border.all(color: t.warning.withValues(alpha: 0.4)),
              ),
              child: Row(
                children: <Widget>[
                  AppIcons.build(AppIcons.warning, size: 18, color: t.warning),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'تنبيه: يوجد ${s.lowStockCount} خامات وصلت للحد الأدنى للمخزون.',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: t.warning),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (s.topItems.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsetsDirectional.all(14),
              decoration: BoxDecoration(
                color: t.surface,
                borderRadius: BorderRadius.circular(ms.cardRadius),
                border: Border.all(color: t.borderSubtle),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text('الأكثر مبيعاً (7 أيام)', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  for (final HomeTopItem item in s.topItems)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(bottom: 6),
                      child: Row(
                        children: <Widget>[
                          Expanded(child: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700))),
                          Text('${item.qty}×', style: TextStyle(color: t.textMuted, fontSize: 12)),
                          const SizedBox(width: 8),
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(Money.fromPiasters(item.revenuePiasters).formatEgp(), style: AppTypography.tabular(TextStyle(fontWeight: FontWeight.w800, color: accentFg, fontSize: 12.5))),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MobileKpi extends StatelessWidget {
  const _MobileKpi(this.label, this.value, this.color, this.bg);
  final String label;
  final String value;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsetsDirectional.all(12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: color, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Text(value, style: AppTypography.tabular(TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: color))),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PayLine extends StatelessWidget {
  const _PayLine(this.label, this.piasters, this.color, {this.bold = false});
  final String label;
  final int piasters;
  final Color color;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Text(label, style: TextStyle(fontSize: bold ? 13 : 12.5, fontWeight: bold ? FontWeight.w800 : FontWeight.w600)),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              Money.fromPiasters(piasters).formatEgp(),
              style: AppTypography.tabular(TextStyle(fontSize: bold ? 13.5 : 12.5, fontWeight: FontWeight.w800, color: color)),
            ),
          ),
        ],
      ),
    );
  }
}