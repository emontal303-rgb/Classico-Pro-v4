import 'package:classico_pro/core/accounting/business_clock.dart';
import 'package:classico_pro/core/accounting/ledger_account_codes.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/printing/report_excel_builder.dart';
import 'package:classico_pro/core/printing/report_pdf_builder.dart';
import 'package:classico_pro/core/settings/reports_models.dart';
import 'package:classico_pro/core/settings/reports_statement_builder.dart';
import 'package:drift/drift.dart';

export 'package:classico_pro/core/settings/reports_models.dart';

/// Fast SQL-aggregated financial reports service matching double-entry truth.
class ReportsService {
  const ReportsService(this.db);

  final AppDatabase db;

  Future<ReportSummaryResult> computeReport({
    required String tenantId,
    required ReportFilter filter,
    int maxStatementRows = 500,
  }) async {
    final Stopwatch sw = Stopwatch()..start();
    final bool useRollupFastPath =
        filter.section == 'all' &&
        filter.pricingGroup == 'all' &&
        filter.staffUserId == null;

    int psRev = 0, loungeRev = 0, creditCol = 0, expenses = 0, salaries = 0;
    int netProfit = 0;
    if (useRollupFastPath) {
      final sums = await _sumFromRollups(tenantId, filter);
      psRev = sums.ps;
      loungeRev = sums.lounge;
      creditCol = sums.credit;
      expenses = sums.exp;
      salaries = sums.sal;
      // Accrual profit from daily rollups (NO credit_collected double-counting!).
      netProfit = sums.net;
    } else {
      if (filter.section == 'all' || filter.section == 'devices') {
        psRev = await _sumSessions(tenantId, filter);
      }
      if (filter.section == 'all' || filter.section == 'lounge') {
        loungeRev = await _sumLounge(tenantId, filter);
      }
      if (filter.section == 'all' || filter.section == 'credit') {
        creditCol = await _sumCreditCollections(tenantId, filter);
      }
      if (filter.section == 'all' || filter.section == 'expenses') {
        expenses = await _sumExpenses(tenantId, filter);
      }
      if (filter.section == 'all' || filter.section == 'salaries') {
        salaries = await _sumSalaries(tenantId, filter);
      }
      // Accrual net = revenues - expenses - salaries (credit collections are
      // cash-flow settlements of already-booked credit revenue).
      netProfit = psRev + loungeRev - expenses - salaries;
    }

    final stmt = await buildReportStatementRows(db, tenantId, filter, maxStatementRows);
    final String q = filter.search.trim().toLowerCase();
    List<ReportStatementRowVm> visibleRows = stmt.rows;
    if (q.isNotEmpty) {
      visibleRows = stmt.rows
          .where(
            (ReportStatementRowVm r) =>
                r.description.toLowerCase().contains(q) ||
                r.sectionLabel.toLowerCase().contains(q) ||
                r.actorName.toLowerCase().contains(q),
          )
          .toList(growable: false);
      psRev = 0;
      loungeRev = 0;
      creditCol = 0;
      expenses = 0;
      salaries = 0;
      int running = 0;
      final List<ReportStatementRowVm> recomputed = <ReportStatementRowVm>[];
      for (final ReportStatementRowVm r in visibleRows) {
        if (r.sectionLabel.contains('أجهزة')) {
          psRev += r.signedAmountPiasters;
        } else if (r.sectionLabel.contains('صالة')) {
          loungeRev += r.signedAmountPiasters;
        } else if (r.sectionLabel.contains('مديونية') ||
            r.sectionLabel.contains('سداد')) {
          creditCol += r.signedAmountPiasters;
        } else if (r.sectionLabel.contains('مصروف')) {
          expenses += r.signedAmountPiasters.abs();
        } else if (r.sectionLabel.contains('رواتب') ||
            r.sectionLabel.contains('موظف')) {
          salaries += r.signedAmountPiasters.abs();
        }
        running += r.signedAmountPiasters;
        recomputed.add(
          ReportStatementRowVm(
            id: r.id,
            occurredAtUtc: r.occurredAtUtc,
            sectionLabel: r.sectionLabel,
            description: r.description,
            actorName: r.actorName,
            branchName: r.branchName,
            signedAmountPiasters: r.signedAmountPiasters,
            runningBalancePiasters: running,
          ),
        );
      }
      visibleRows = recomputed;
      netProfit = psRev + loungeRev - expenses - salaries;
    }
    final channels = await _sumPaymentChannels(tenantId, filter);
    sw.stop();
    return ReportSummaryResult(
      psRevenuePiasters: psRev,
      loungeRevenuePiasters: loungeRev,
      creditCollectedPiasters: creditCol,
      expensesPiasters: expenses,
      salariesPiasters: salaries,
      netProfitPiasters: netProfit,
      cashNetPiasters: channels.cash,
      instapayNetPiasters: channels.instapay,
      walletNetPiasters: channels.wallet,
      creditIssuedPiasters: channels.creditIssued,
      statementRows: visibleRows,
      elapsedMs: sw.elapsedMilliseconds,
      isStatementTruncated: stmt.truncated,
    );
  }

  Future<({int cash, int instapay, int wallet, int creditIssued})>
  _sumPaymentChannels(String tenantId, ReportFilter f) async {
    final List<String> where = <String>['je.tenant_id = ?'];
    final List<Variable<Object>> vars = <Variable<Object>>[Variable.withString(tenantId)];
    if (f.branchId != null) {
      where.add('je.branch_id = ?');
      vars.add(Variable.withString(f.branchId!));
    }
    if (f.staffUserId != null) {
      where.add('je.processed_by_user_id = ?');
      vars.add(Variable.withString(f.staffUserId!));
    }
    if (f.fromUtc != null) {
      where.add('je.posted_at >= ?');
      vars.add(Variable.withString(f.fromUtc!.toUtc().toIso8601String()));
    }
    if (f.toUtc != null) {
      where.add('je.posted_at < ?');
      vars.add(Variable.withString(f.toUtc!.toUtc().toIso8601String()));
    }
    final List<QueryRow> rows = await db
        .customSelect(
          'SELECT la.code AS code, '
          'COALESCE(SUM(jl.amount_piasters), 0) AS net_sum, '
          "COALESCE(SUM(CASE WHEN je.entry_kind = 'credit_sale' AND jl.amount_piasters > 0 THEN jl.amount_piasters ELSE 0 END), 0) AS credit_sum "
          'FROM journal_lines jl '
          'JOIN journal_entries je ON je.id = jl.journal_entry_id '
          'JOIN ledger_accounts la ON la.id = jl.account_id '
          'WHERE ${where.join(' AND ')} '
          'AND la.code IN (?, ?, ?, ?) '
          'GROUP BY la.code;',
          variables: <Variable<Object>>[
            ...vars,
            Variable.withString(LedgerAccountCodes.cashDrawer),
            Variable.withString(LedgerAccountCodes.instapay),
            Variable.withString(LedgerAccountCodes.vodafoneCash),
            Variable.withString(LedgerAccountCodes.customerReceivables),
          ],
        )
        .get();
    int cash = 0, instapay = 0, wallet = 0, creditIssued = 0;
    for (final QueryRow r in rows) {
      final String code = r.read<String>('code');
      if (code == LedgerAccountCodes.cashDrawer) cash = r.read<int>('net_sum');
      if (code == LedgerAccountCodes.instapay) instapay = r.read<int>('net_sum');
      if (code == LedgerAccountCodes.vodafoneCash) wallet = r.read<int>('net_sum');
      if (code == LedgerAccountCodes.customerReceivables) creditIssued = r.read<int>('credit_sum');
    }
    return (cash: cash, instapay: instapay, wallet: wallet, creditIssued: creditIssued);
  }

  ReportPdfDocument toPdfDocument({
    required String businessName,
    required ReportSummaryResult result,
  }) => buildReportPdfDocument(businessName: businessName, result: result);

  ExcelTablePayload toExcelPayload({
    required String businessName,
    required ReportSummaryResult result,
  }) => buildReportExcelPayload(businessName: businessName, result: result);

  Future<({int ps, int lounge, int credit, int exp, int sal, int net})>
  _sumFromRollups(String tenantId, ReportFilter f) async {
    final List<String> where = <String>['tenant_id = ?'];
    final List<Variable<Object>> vars = <Variable<Object>>[Variable.withString(tenantId)];
    if (f.branchId != null) {
      where.add('branch_id = ?');
      vars.add(Variable.withString(f.branchId!));
    }
    if (f.fromUtc != null) {
      where.add('summary_date >= ?');
      vars.add(Variable.withString(BusinessClock.businessDateKey(f.fromUtc!)));
    }
    if (f.toUtc != null) {
      where.add('summary_date < ?');
      vars.add(Variable.withString(BusinessClock.businessDateKey(f.toUtc!)));
    }
    final QueryRow row = await db
        .customSelect(
          'SELECT COALESCE(SUM(ps_revenue_piasters), 0) AS ps, '
          'COALESCE(SUM(lounge_revenue_piasters), 0) AS lounge, '
          'COALESCE(SUM(credit_collected_piasters), 0) AS credit, '
          'COALESCE(SUM(expenses_piasters), 0) AS exp, '
          'COALESCE(SUM(salaries_piasters), 0) AS sal, '
          'COALESCE(SUM(net_profit_piasters), 0) AS net '
          'FROM daily_financial_summaries WHERE ${where.join(' AND ')};',
          variables: vars,
        )
        .getSingle();
    final int ps = row.read<int>('ps');
    final int lounge = row.read<int>('lounge');
    final int exp = row.read<int>('exp');
    final int sal = row.read<int>('sal');
    final int storedNet = row.read<int>('net');
    return (
      ps: ps,
      lounge: lounge,
      credit: row.read<int>('credit'),
      exp: exp,
      sal: sal,
      // Honor stored net_profit_piasters when populated; fallback to accrual
      // formula for externally seeded rollups that omit net_profit_piasters.
      net: storedNet != 0 || (ps == 0 && lounge == 0 && exp == 0 && sal == 0)
          ? storedNet
          : (ps + lounge - exp - sal),
    );
  }

  Future<int> _sumSessions(String tenantId, ReportFilter f) => _singleSum(
    table: 'sessions',
    amountCol: 'total_piasters',
    dateCol: 'created_at',
    tenantId: tenantId,
    filter: f,
    extraWhere: const <String>['deleted_at IS NULL', "status = 'closed'"],
    includePricing: true,
  );

  Future<int> _sumLounge(String tenantId, ReportFilter f) => _singleSum(
    table: 'lounge_invoices',
    amountCol: 'total_piasters',
    dateCol: 'created_at',
    tenantId: tenantId,
    filter: f,
    // Keep accrual parity with sessions & daily_financial_summaries.
    extraWhere: const <String>['deleted_at IS NULL', "status = 'closed'"],
  );

  Future<int> _sumCreditCollections(String tenantId, ReportFilter f) => _singleSum(
    table: 'customer_ledger',
    amountCol: 'ABS(amount_piasters)',
    dateCol: 'posted_at',
    tenantId: tenantId,
    filter: f,
    extraWhere: const <String>["entry_type = 'payment'"],
    includeBranch: true,
  );

  Future<int> _sumExpenses(String tenantId, ReportFilter f) => _singleSum(
    table: 'expenses',
    amountCol: 'amount_piasters',
    dateCol: 'occurred_at',
    tenantId: tenantId,
    filter: f,
    extraWhere: const <String>['deleted_at IS NULL', 'is_voided = 0'],
  );

  Future<int> _sumSalaries(String tenantId, ReportFilter f) => _singleSum(
    table: 'salary_records',
    amountCol: 'amount_piasters',
    dateCol: 'occurred_at',
    tenantId: tenantId,
    filter: f,
    extraWhere: const <String>['deleted_at IS NULL', 'is_voided = 0'],
  );

  Future<int> _singleSum({
    required String table,
    required String amountCol,
    required String dateCol,
    required String tenantId,
    required ReportFilter filter,
    required List<String> extraWhere,
    bool includeBranch = true,
    bool includePricing = false,
  }) async {
    final List<String> where = <String>['tenant_id = ?', ...extraWhere];
    final List<Variable<Object>> vars = <Variable<Object>>[Variable.withString(tenantId)];
    if (includeBranch && filter.branchId != null) {
      where.add('branch_id = ?');
      vars.add(Variable.withString(filter.branchId!));
    }
    if (filter.staffUserId != null) {
      where.add('processed_by_user_id = ?');
      vars.add(Variable.withString(filter.staffUserId!));
    }
    if (includePricing && filter.pricingGroup != 'all') {
      where.add('pricing_type_name = ?');
      vars.add(Variable.withString(filter.pricingGroup));
    }
    if (filter.fromUtc != null) {
      where.add('$dateCol >= ?');
      vars.add(Variable.withString(filter.fromUtc!.toUtc().toIso8601String()));
    }
    if (filter.toUtc != null) {
      where.add('$dateCol < ?');
      vars.add(Variable.withString(filter.toUtc!.toUtc().toIso8601String()));
    }
    final QueryRow row = await db
        .customSelect(
          'SELECT COALESCE(SUM($amountCol), 0) AS s FROM $table WHERE ${where.join(' AND ')};',
          variables: vars,
        )
        .getSingle();
    return row.read<int>('s');
  }

}
