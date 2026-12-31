import 'package:classico_pro/core/accounting/business_clock.dart';
import 'package:classico_pro/core/accounting/ledger_account_codes.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/settings/analytics_extra_queries.dart';
import 'package:classico_pro/core/settings/analytics_item_queries.dart';
import 'package:classico_pro/core/settings/analytics_models.dart';
import 'package:drift/drift.dart';

export 'package:classico_pro/core/settings/analytics_models.dart';

/// Fast SQL-backed BI analytics service implementing all 9 charts on an
/// **accrual basis** (zero `credit_collected_piasters` double-counting!).
class AnalyticsService {
  const AnalyticsService(this.db);

  final AppDatabase db;

  Future<BiAnalyticsSnapshot> loadAnalytics({
    required String tenantId,
    required DateTime fromUtc,
    required DateTime toUtc,
    String? branchId,
    String? selectedItemName,
  }) async {
    final Stopwatch sw = Stopwatch()..start();
    final String fromIso = BusinessClock.businessDateKey(fromUtc);
    final String toIso = BusinessClock.businessDateKey(toUtc);
    final String fromTs = fromUtc.toUtc().toIso8601String();
    final String toTs = toUtc.toUtc().toIso8601String();

    final kpis = await _loadSummaryKpis(tenantId, fromIso, toIso, branchId);
    final branches = await _loadBranchComparison(tenantId, fromIso, toIso);
    final hours = await loadBiPeakHours(db, tenantId, fromTs, toTs, branchId);
    final items = await loadBiItems(db, tenantId, fromTs, toTs, branchId: branchId);
    final staff = await loadBiStaffPerformance(db, tenantId, fromTs, toTs, branchId);
    final days14 = await _loadIncomeVsExpenses14d(tenantId, branchId);
    final debt = await _loadDebtAnalysis(tenantId, fromUtc, toUtc);
    final months12 = await _loadMonthlyProfits12m(tenantId, branchId);
    final devices = await loadBiDevicesUsage(db, tenantId, fromTs, toTs, branchId);
    final weekdays = await loadBiWeekdaySales(db, tenantId, fromIso, toIso, branchId);
    final psVsLounge = await loadBiPsVsLounge14d(db, tenantId, branchId);
    final margins = await loadBiItemMargins(db, tenantId);

    final String? itemTarget = selectedItemName ??
        (items.allNames.isNotEmpty ? items.allNames.first : null);
    final BiSingleItemInquiry? single = itemTarget == null
        ? null
        : await loadBiSingleItem(db, tenantId, fromTs, toTs, itemTarget, branchId: branchId);

    sw.stop();
    return BiAnalyticsSnapshot(
      totalRevenuePiasters: kpis.totalRev,
      totalOutflowPiasters: kpis.totalOut,
      netProfitPiasters: kpis.netProfit,
      branchComparison: branches,
      peakHours: hours,
      topItems: items.top7,
      availableSoldItemNames: items.allNames,
      singleItemInquiry: single,
      psRevenuePiasters: kpis.psRev,
      loungeRevenuePiasters: kpis.loungeRev,
      staffPerformance: staff,
      incomeVsExpenses14d: days14,
      debtCollectedPiasters: debt.collected,
      debtRemainingPiasters: debt.remaining,
      top5Debtors: debt.top5,
      monthlyProfits12m: months12,
      deviceUsage: devices,
      weekdaySales: weekdays,
      psVsLounge14d: psVsLounge,
      itemMargins: margins,
      elapsedMs: sw.elapsedMilliseconds,
    );
  }

  Future<({int totalRev, int totalOut, int psRev, int loungeRev, int netProfit})>
  _loadSummaryKpis(String tenantId, String fromIso, String toIso, String? branchId) async {
    final String branchSql = branchId != null ? ' AND branch_id = ?' : '';
    final QueryRow row = await db
        .customSelect(
          'SELECT COALESCE(SUM(ps_revenue_piasters), 0) AS ps, '
          'COALESCE(SUM(lounge_revenue_piasters), 0) AS lounge, '
          'COALESCE(SUM(tournament_revenue_piasters), 0) AS tourn, '
          'COALESCE(SUM(cogs_piasters), 0) AS cogs, '
          'COALESCE(SUM(waste_piasters), 0) AS waste, '
          'COALESCE(SUM(expenses_piasters), 0) AS exp, '
          'COALESCE(SUM(salaries_piasters), 0) AS sal, '
          'COALESCE(SUM(net_profit_piasters), 0) AS net '
          'FROM daily_financial_summaries '
          'WHERE tenant_id = ? AND summary_date >= ? AND summary_date < ?$branchSql;',
          variables: <Variable<Object>>[
            Variable.withString(tenantId),
            Variable.withString(fromIso),
            Variable.withString(toIso),
            if (branchId != null) Variable.withString(branchId),
          ],
        )
        .getSingle();
    final int ps = row.read<int>('ps');
    final int lounge = row.read<int>('lounge');
    final int totalRev = ps + lounge + row.read<int>('tourn');
    final int totalOut =
        row.read<int>('cogs') +
        row.read<int>('waste') +
        row.read<int>('exp') +
        row.read<int>('sal');
    final int storedNet = row.read<int>('net');
    return (
      totalRev: totalRev,
      totalOut: totalOut,
      psRev: ps,
      loungeRev: lounge,
      netProfit: storedNet != 0 || (totalRev == 0 && totalOut == 0)
          ? storedNet
          : (totalRev - totalOut),
    );
  }

  Future<List<BiLabeledValue>> _loadBranchComparison(
    String tenantId,
    String fromIso,
    String toIso,
  ) async {
    final List<QueryRow> rows = await db
        .customSelect(
          "SELECT COALESCE(b.name, 'الرئيسي') AS bname, "
          'COALESCE(SUM(d.ps_revenue_piasters + d.lounge_revenue_piasters + d.tournament_revenue_piasters), 0) AS sales, '
          'COALESCE(SUM(CASE WHEN d.net_profit_piasters <> 0 THEN d.net_profit_piasters '
          'ELSE (d.ps_revenue_piasters + d.lounge_revenue_piasters + d.tournament_revenue_piasters - d.cogs_piasters - d.waste_piasters - d.expenses_piasters - d.salaries_piasters) END), 0) AS net '
          'FROM daily_financial_summaries d LEFT JOIN branches b ON b.id = d.branch_id '
          'WHERE d.tenant_id = ? AND d.summary_date >= ? AND d.summary_date < ? '
          'GROUP BY b.id, b.name ORDER BY sales DESC LIMIT 10;',
          variables: <Variable<Object>>[
            Variable.withString(tenantId),
            Variable.withString(fromIso),
            Variable.withString(toIso),
          ],
        )
        .get();
    return rows
        .map(
          (QueryRow r) => BiLabeledValue(
            label: r.read<String>('bname'),
            primaryPiasters: r.read<int>('sales'),
            secondaryPiasters: r.read<int>('net'),
          ),
        )
        .toList(growable: false);
  }

  Future<List<BiLabeledValue>> _loadIncomeVsExpenses14d(
    String tenantId,
    String? branchId,
  ) async {
    final String branchSql = branchId != null ? ' AND branch_id = ?' : '';
    final List<QueryRow> rows = await db
        .customSelect(
          'SELECT summary_date, '
          'SUM(ps_revenue_piasters + lounge_revenue_piasters + tournament_revenue_piasters) AS rev, '
          'SUM(cogs_piasters + waste_piasters + expenses_piasters + salaries_piasters) AS outf '
          'FROM daily_financial_summaries WHERE tenant_id = ?$branchSql '
          'GROUP BY summary_date ORDER BY summary_date DESC LIMIT 14;',
          variables: <Variable<Object>>[
            Variable.withString(tenantId),
            if (branchId != null) Variable.withString(branchId),
          ],
        )
        .get();
    return rows.reversed
        .map((QueryRow r) {
          final String d = r.read<String>('summary_date');
          return BiLabeledValue(
            label: d.length >= 10 ? d.substring(5) : d,
            primaryPiasters: r.read<int>('rev'),
            secondaryPiasters: r.read<int>('outf'),
          );
        })
        .toList(growable: false);
  }

  Future<({int collected, int remaining, List<BiLabeledValue> top5})>
  _loadDebtAnalysis(String tenantId, DateTime fromUtc, DateTime toUtc) async {
    final int collected = await db.accountingDao.sumCreditCollectionsPiasters(
      tenantId: tenantId,
      arAccountCode: LedgerAccountCodes.customerReceivables,
      fromUtc: fromUtc,
      toUtc: toUtc,
    );
    final QueryRow remRow = await db
        .customSelect(
          'SELECT COALESCE(SUM(balance_piasters), 0) AS rem FROM customers '
          'WHERE tenant_id = ? AND deleted_at IS NULL AND balance_piasters > 0;',
          variables: <Variable<Object>>[Variable.withString(tenantId)],
        )
        .getSingle();
    final List<QueryRow> topRows = await db
        .customSelect(
          'SELECT name, balance_piasters FROM customers '
          'WHERE tenant_id = ? AND deleted_at IS NULL AND balance_piasters > 0 '
          'ORDER BY balance_piasters DESC LIMIT 5;',
          variables: <Variable<Object>>[Variable.withString(tenantId)],
        )
        .get();
    return (
      collected: collected,
      remaining: remRow.read<int>('rem'),
      top5: topRows
          .map(
            (QueryRow r) => BiLabeledValue(
              label: r.read<String>('name'),
              primaryPiasters: r.read<int>('balance_piasters'),
            ),
          )
          .toList(growable: false),
    );
  }

  Future<List<BiLabeledValue>> _loadMonthlyProfits12m(
    String tenantId,
    String? branchId,
  ) async {
    final String branchSql = branchId != null ? ' AND branch_id = ?' : '';
    final List<QueryRow> rows = await db
        .customSelect(
          'SELECT substr(summary_date, 1, 7) AS ym, '
          'SUM(CASE WHEN net_profit_piasters <> 0 THEN net_profit_piasters '
          'ELSE (ps_revenue_piasters + lounge_revenue_piasters + tournament_revenue_piasters - cogs_piasters - waste_piasters - expenses_piasters - salaries_piasters) END) AS net '
          'FROM daily_financial_summaries WHERE tenant_id = ?$branchSql '
          'GROUP BY ym ORDER BY ym DESC LIMIT 12;',
          variables: <Variable<Object>>[
            Variable.withString(tenantId),
            if (branchId != null) Variable.withString(branchId),
          ],
        )
        .get();
    return rows.reversed
        .map(
          (QueryRow r) => BiLabeledValue(
            label: r.read<String>('ym'),
            primaryPiasters: r.read<int>('net'),
          ),
        )
        .toList(growable: false);
  }
}
