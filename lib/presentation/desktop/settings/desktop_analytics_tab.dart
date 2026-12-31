import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/settings/analytics_controller.dart';
import 'package:classico_pro/core/settings/branch_scope_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/presentation/desktop/settings/desktop_bi_chart_cards.dart';
import 'package:classico_pro/presentation/desktop/settings/desktop_bi_extra_charts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// All 9 theme-reactive BI Analytics charts from `FEATURE_AUDIT_V3.md §8`.
class DesktopAnalyticsTab extends ConsumerStatefulWidget {
  const DesktopAnalyticsTab({super.key});

  @override
  ConsumerState<DesktopAnalyticsTab> createState() => _DesktopAnalyticsTabState();
}

class _DesktopAnalyticsTabState extends ConsumerState<DesktopAnalyticsTab> {
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(
      () => ref
          .read(analyticsProvider.notifier)
          .refresh(branchId: ref.read(branchScopeProvider).effectiveBranchId),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final AnalyticsState state = ref.watch(analyticsProvider);
    final BiAnalyticsSnapshot? snap = state.snapshot;
    final List<Color> palette = <Color>[
      tokens.accent,
      tokens.info,
      tokens.success,
      tokens.purple,
      tokens.warning,
      tokens.danger,
      tokens.accentStrong,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            OutlinedButton.icon(
              onPressed: _pickRange,
              icon: AppIcons.build(AppIcons.calendar, size: 15),
              label: const Text('تحديد فترة التحليل'),
            ),
            FilledButton.icon(
              onPressed: () => ref.read(analyticsProvider.notifier).refresh(
                branchId: ref.read(branchScopeProvider).effectiveBranchId,
              ),
              icon: AppIcons.build(AppIcons.refresh, size: 15, color: tokens.onAccent),
              label: const Text('تطبيق'),
            ),
            if (snap != null)
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  '${snap.elapsedMs} ms',
                  style: AppTypography.tabular(
                    TextStyle(fontSize: 12, color: tokens.textMuted),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (state.isLoading && snap == null)
          const Expanded(child: Center(child: CircularProgressIndicator()))
        else if (snap == null)
          const Expanded(child: Center(child: Text('لا توجد بيانات تحليلية.')))
        else
          Expanded(
            child: ListView(
              children: <Widget>[
                // 3 KPI Summary Cards
                Row(
                  children: <Widget>[
                    BiKpiTile(label: 'الإيرادات', piasters: snap.totalRevenuePiasters, color: tokens.success, bg: tokens.successSoft),
                    const SizedBox(width: 8),
                    BiKpiTile(label: 'المصروفات والرواتب', piasters: snap.totalOutflowPiasters, color: tokens.danger, bg: tokens.dangerSoft),
                    const SizedBox(width: 8),
                    BiKpiTile(label: 'صافي الربح', piasters: snap.netProfitPiasters, color: tokens.isDark ? tokens.accent : tokens.accentStrong, bg: tokens.accentSoft),
                  ],
                ),
                const SizedBox(height: 12),
                // Chart 1: Branch comparison
                if (snap.branchComparison.isNotEmpty) ...<Widget>[
                  BiChartCard(
                    title: '1. مقارنة الفروع (المبيعات مقابل الصافي)',
                    child: BiBarChart(
                      items: snap.branchComparison,
                      primaryColor: tokens.accent,
                      secondaryColor: tokens.success,
                      showSecondary: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                // Chart 2 & Chart 3 side by side
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: BiChartCard(
                        title: '2. أكثر الساعات ازدحاماً (توقيت 12 ساعة)',
                        trailing: snap.peakHourLabel == null
                            ? null
                            : Container(
                                padding: const EdgeInsetsDirectional.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: tokens.info.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  'الذروة: ${snap.peakHourLabel}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: tokens.info,
                                  ),
                                ),
                              ),
                        child: BiAreaChart(
                          items: snap.peakHours,
                          primaryColor: tokens.info,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: BiChartCard(
                        title: '3. أكثر 7 أصناف مبيعاً',
                        trailing: TextButton.icon(
                          onPressed: () => ref
                              .read(analyticsProvider.notifier)
                              .toggleItemsChartMode(),
                          icon: AppIcons.build(
                            state.itemsAsBar ? AppIcons.chartPie : AppIcons.chartBar,
                            size: 16,
                          ),
                          label: Text(state.itemsAsBar ? 'Donut' : 'Bar'),
                        ),
                        child: state.itemsAsBar
                            ? BiBarChart(items: snap.topItems, primaryColor: tokens.purple)
                            : BiDonutChart(items: snap.topItems, palette: palette),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                BiChartCard(
                  title: '4. استعلام مبيعات صنف محدد',
                  trailing: _buildSingleItemTrailing(snap, state),
                  height: 290,
                  child: _buildSingleItem(snap.singleItemInquiry, state.singleItemChannelMode, tokens),
                ),
                const SizedBox(height: 12),
                // Chart 5 & 6
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: BiChartCard(
                        title: '5. نسبة إيرادات الأجهزة مقابل الصالة',
                        child: BiDonutChart(
                          items: <BiLabeledValue>[
                            BiLabeledValue(label: 'الأجهزة', primaryPiasters: snap.psRevenuePiasters),
                            BiLabeledValue(label: 'الصالة', primaryPiasters: snap.loungeRevenuePiasters),
                          ],
                          palette: <Color>[tokens.accent, tokens.purple],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: BiChartCard(
                        title: '6. أداء الموظفين في المبيعات',
                        child: BiBarChart(
                          items: snap.staffPerformance,
                          primaryColor: tokens.success,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // Chart 7: Last 14 active days income vs expenses
                BiChartCard(
                  title: '7. الإيرادات مقابل المصروفات (آخر 14 يوماً نشطاً)',
                  child: BiAreaChart(
                    items: snap.incomeVsExpenses14d,
                    primaryColor: tokens.success,
                    secondaryColor: tokens.danger,
                    showSecondary: true,
                  ),
                ),
                const SizedBox(height: 12),
                // Chart 8 & 9
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: BiChartCard(
                        title: '8. تحليل الديون (المحصل مقابل المتبقي + أعلى 5)',
                        height: 330,
                        child: Column(
                          children: <Widget>[
                            Expanded(
                              child: BiDonutChart(
                                items: <BiLabeledValue>[
                                  BiLabeledValue(label: 'محصل', primaryPiasters: snap.debtCollectedPiasters),
                                  BiLabeledValue(label: 'متبقي بالسوق', primaryPiasters: snap.debtRemainingPiasters),
                                ],
                                palette: <Color>[tokens.success, tokens.danger],
                              ),
                            ),
                            if (snap.top5Debtors.isNotEmpty) ...<Widget>[
                              Divider(color: tokens.borderSubtle),
                              for (final BiLabeledValue d in snap.top5Debtors)
                                Row(
                                  children: <Widget>[
                                    Expanded(
                                      child: Text(
                                        d.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Directionality(
                                      textDirection: TextDirection.ltr,
                                      child: Text(
                                        Money.fromPiasters(d.primaryPiasters).formatEgp(),
                                        style: AppTypography.tabular(
                                          TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: tokens.danger),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: BiChartCard(
                        title: '9. صافي الأرباح الشهرية (آخر 12 شهراً)',
                        height: 330,
                        child: BiBarChart(
                          items: snap.monthlyProfits12m,
                          primaryColor: tokens.accentStrong,
                        ),
                      ),
                    ),
                  ],
                ),
                DesktopBiExtraCharts(snap: snap),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildSingleItemTrailing(BiAnalyticsSnapshot snap, AnalyticsState state) =>
      Wrap(
        spacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          if (snap.availableSoldItemNames.isNotEmpty)
            SizedBox(
              width: 185,
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: snap.availableSoldItemNames.contains(state.selectedItemName)
                    ? state.selectedItemName
                    : snap.availableSoldItemNames.first,
                decoration: const InputDecoration(isDense: true),
                items: snap.availableSoldItemNames
                    .map((String n) => DropdownMenuItem(value: n, child: Text(n, overflow: TextOverflow.ellipsis)))
                    .toList(growable: false),
                onChanged: (String? v) => ref
                    .read(analyticsProvider.notifier)
                    .refresh(
                      branchId: ref.read(branchScopeProvider).effectiveBranchId,
                      selectedItemName: v,
                    ),
              ),
            ),
          TextButton(
            onPressed: () => ref.read(analyticsProvider.notifier).toggleSingleItemMode(),
            child: Text(state.singleItemChannelMode ? 'يومي' : 'أجهزة / صالة'),
          ),
        ],
      );

  Widget _buildSingleItem(
    BiSingleItemInquiry? inquiry,
    bool channelMode,
    AppTokens tokens,
  ) {
    if (inquiry == null) {
      return Center(
        child: Text(
          'لا توجد مبيعات أصناف ضمن الفترة المختارة.',
          style: TextStyle(color: tokens.textMuted),
        ),
      );
    }
    return Column(
      children: <Widget>[
        Row(
          children: <Widget>[
            BiMiniKpi(label: 'إجمالي الكمية', value: '${inquiry.totalQty}', color: tokens.info),
            BiMiniKpi(label: 'إجمالي الإيراد', value: Money.fromPiasters(inquiry.totalRevenuePiasters).formatEgp(), color: tokens.success),
            BiMiniKpi(label: 'مبيعات الأجهزة', value: '${inquiry.psQty}', color: tokens.accent),
            BiMiniKpi(label: 'مبيعات الصالة', value: '${inquiry.loungeQty}', color: tokens.purple),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: channelMode
              ? BiBarChart(
                  items: <BiLabeledValue>[
                    BiLabeledValue(label: 'الأجهزة', primaryPiasters: inquiry.psRevenuePiasters),
                    BiLabeledValue(label: 'الصالة', primaryPiasters: inquiry.loungeRevenuePiasters),
                  ],
                  primaryColor: tokens.accent,
                )
              : BiBarChart(
                  items: inquiry.dailySeries
                      .map(
                        (BiSingleItemDailyPoint pt) => BiLabeledValue(
                          label: pt.dateLabel,
                          primaryPiasters: pt.psRevenuePiasters,
                          secondaryPiasters: pt.loungeRevenuePiasters,
                        ),
                      )
                      .toList(growable: false),
                  primaryColor: tokens.accent,
                  secondaryColor: tokens.purple,
                  showSecondary: true,
                ),
        ),
      ],
    );
  }

  Future<void> _pickRange() async {
    final DateTimeRange? picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked == null) return;
    await ref.read(analyticsProvider.notifier).refresh(
      fromUtc: picked.start.toUtc(),
      toUtc: picked.end.add(const Duration(days: 1)).toUtc(),
      branchId: ref.read(branchScopeProvider).effectiveBranchId,
    );
  }
}
