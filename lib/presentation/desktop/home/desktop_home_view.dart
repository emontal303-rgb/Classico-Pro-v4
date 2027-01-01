import 'package:classico_pro/app/app_routes.dart';
import 'package:classico_pro/core/accounting/business_clock.dart';
import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/home/home_dashboard_controller.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/presentation/desktop/home/desktop_home_charts.dart';
import 'package:classico_pro/presentation/desktop/theme/desktop_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Luxury Windows Desktop `الرئيسية` executive dashboard (Stripe/Linear-inspired,
/// fast 3-second overview, 0% imports from `mobile/`).
class DesktopHomeView extends ConsumerStatefulWidget {
  const DesktopHomeView({super.key});

  @override
  ConsumerState<DesktopHomeView> createState() => _DesktopHomeViewState();
}

class _DesktopHomeViewState extends ConsumerState<DesktopHomeView> {
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() => ref.read(homeDashboardProvider.notifier).refresh());
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens t = AppTokens.of(context);
    final DesktopDesignSystem ds = DesktopDesignSystem.of(context);
    final HomeDashboardState s = ref.watch(homeDashboardProvider);
    final StaffSession? staff = ref.watch(activeStaffSessionProvider);
    final Color accentFg = t.isDark ? t.accent : t.accentStrong;
    final DateTime wall = BusinessClock.toCairoWallTime(DateTime.now().toUtc());
    final String dateStr =
        '${wall.year}-${wall.month.toString().padLeft(2, '0')}-${wall.day.toString().padLeft(2, '0')}';

    return SingleChildScrollView(
      padding: EdgeInsetsDirectional.all(ds.panelPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Hero Header Strip
          Container(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 20, vertical: 16),
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: t.borderSubtle),
            ),
            child: Row(
              children: <Widget>[
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: t.accentSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Center(
                    child: AppIcons.build(AppIcons.homeActive, size: 24, color: accentFg),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'مرحباً، ${staff?.effectiveName ?? 'المدير'} — ${staff?.businessName ?? 'Classico Pro'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'نظرة تنفيذية فورية · $dateStr',
                        style: TextStyle(fontSize: 12.5, color: t.textSecondary),
                      ),
                    ],
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => ref.read(homeDashboardProvider.notifier).refresh(),
                  icon: AppIcons.build(AppIcons.refresh, size: 15),
                  label: const Text('تحديث'),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: () => context.go(AppRoutes.monitoring),
                  icon: AppIcons.build(AppIcons.monitoringActive, size: 16, color: t.onAccent),
                  label: const Text('الأجهزة'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () => context.go(AppRoutes.lounge),
                  icon: AppIcons.build(AppIcons.loungeRegular, size: 16),
                  label: const Text('الصالة'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // 5-KPI Strip
          Row(
            children: <Widget>[
              _KpiCard(icon: AppIcons.chartLine, label: 'إيرادات اليوم', value: Money.fromPiasters(s.todayRevenuePiasters).formatEgp(), sub: 'أجهزة + صالة', color: accentFg, bg: t.accentSoft),
              const SizedBox(width: 10),
              _KpiCard(icon: AppIcons.coins, label: 'صافي الربح اليوم', value: Money.fromPiasters(s.todayNetProfitPiasters).formatEgp(), sub: 'بعد المصروفات والرواتب', color: s.todayNetProfitPiasters >= 0 ? t.success : t.danger, bg: s.todayNetProfitPiasters >= 0 ? t.successSoft : t.dangerSoft),
              const SizedBox(width: 10),
              _KpiCard(icon: AppIcons.monitoringActive, label: 'أجهزة نشطة الآن', value: '${s.runningDevices} / ${s.totalDevices}', sub: s.lowTimeDevices > 0 ? '${s.lowTimeDevices} قرب الانتهاء' : '${s.freeDevices} متاح الآن', color: t.info, bg: t.infoSoft),
              const SizedBox(width: 10),
              _KpiCard(icon: AppIcons.loungeActive, label: 'فواتير الصالة', value: '${s.openLoungeCount}', sub: Money.fromPiasters(s.openLoungeTotalPiasters).formatEgp(), color: t.purple, bg: t.purpleSoft),
              const SizedBox(width: 10),
              _KpiCard(icon: s.lowStockCount > 0 ? AppIcons.warning : AppIcons.packageBox, label: 'نواقص المخزون', value: '${s.lowStockCount}', sub: s.lowStockCount > 0 ? 'تحتاج إعادة تعبئة' : 'المخزون ممتاز', color: s.lowStockCount > 0 ? t.warning : t.success, bg: s.lowStockCount > 0 ? t.warningSoft : t.successSoft),
            ],
          ),
          const SizedBox(height: 12),
          // Middle Row: Mini Live Monitor + Payment Channels
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                flex: 5,
                child: _MiniMonitorCard(state: s),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 4,
                child: DesktopHomePaymentCard(state: s),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Bottom Row: 7-Day Revenue Chart + Top 5 Selling Items
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                flex: 6,
                child: DesktopHomeRevenueChartCard(days: s.last7Days),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 4,
                child: DesktopHomeTopItemsCard(items: s.topItems),
              ),
            ],
          ),
          if (s.topDebtors.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsetsDirectional.all(14),
              decoration: BoxDecoration(
                color: t.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: t.borderSubtle),
              ),
              child: Row(
                children: <Widget>[
                  AppIcons.build(AppIcons.customersActive, size: 19, color: t.danger),
                  const SizedBox(width: 8),
                  const Text('أعلى العملاء أجلاً:', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: s.topDebtors
                          .map(
                            (d) => Container(
                              padding: const EdgeInsetsDirectional.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: t.dangerSoft,
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                '${d.name}: ${Money.fromPiasters(d.balancePiasters).formatEgp()}',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: t.danger),
                              ),
                            ),
                          )
                          .toList(growable: false),
                    ),
                  ),
                  TextButton(
                    onPressed: () => context.go(AppRoutes.customers),
                    child: const Text('عرض العملاء'),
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

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.sub,
    required this.color,
    required this.bg,
  });

  final AppIcon icon;
  final String label;
  final String value;
  final String sub;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = AppTokens.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsetsDirectional.all(14),
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: t.borderSubtle),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(9)),
                  child: Center(child: AppIcons.build(icon, size: 17, color: color)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: t.textSecondary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  value,
                  style: AppTypography.tabular(
                    TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: t.textPrimary),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 3),
            Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: color, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

class _MiniMonitorCard extends StatelessWidget {
  const _MiniMonitorCard({required this.state});
  final HomeDashboardState state;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = AppTokens.of(context);
    final Color accentFg = t.isDark ? t.accent : t.accentStrong;
    final double occ = state.totalDevices <= 0
        ? 0
        : (state.runningDevices / state.totalDevices).clamp(0.0, 1.0);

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
              AppIcons.build(AppIcons.desktop, size: 19, color: accentFg),
              const SizedBox(width: 8),
              Text('مراقبة الصالة والأجهزة الحية', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => context.go(AppRoutes.monitoring),
                  child: Container(
                    padding: const EdgeInsetsDirectional.all(14),
                    decoration: BoxDecoration(
                      color: t.surfaceElevated,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: t.borderSubtle),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            AppIcons.build(AppIcons.monitoringActive, size: 20, color: accentFg),
                            const Spacer(),
                            Text('${(occ * 100).round()}% إشغال', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: accentFg)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text('الأجهزة والترابيزات', style: TextStyle(fontWeight: FontWeight.w800, color: t.textPrimary)),
                        const SizedBox(height: 6),
                        LinearProgressIndicator(value: occ, minHeight: 7, borderRadius: BorderRadius.circular(4), backgroundColor: t.surface, color: accentFg),
                        const SizedBox(height: 8),
                        Text('شغال: ${state.runningDevices} · متاح: ${state.freeDevices}', style: TextStyle(fontSize: 12, color: t.textSecondary)),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => context.go(AppRoutes.lounge),
                  child: Container(
                    padding: const EdgeInsetsDirectional.all(14),
                    decoration: BoxDecoration(
                      color: t.surfaceElevated,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: t.borderSubtle),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            AppIcons.build(AppIcons.loungeActive, size: 20, color: t.info),
                            const Spacer(),
                            Text('${state.openLoungeCount} مفتوحة', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: t.info)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text('الصالة والكافيه', style: TextStyle(fontWeight: FontWeight.w800, color: t.textPrimary)),
                        const SizedBox(height: 6),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            Money.fromPiasters(state.openLoungeTotalPiasters).formatEgp(),
                            style: AppTypography.tabular(TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: t.info)),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text('إجمالي الفواتير المفتوحة الآن', style: TextStyle(fontSize: 11.5, color: t.textSecondary)),
                      ],
                    ),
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