import 'package:classico_pro/core/accounting/business_clock.dart';
import 'package:classico_pro/core/accounting/ledger_account_codes.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class HomeDayPoint {
  const HomeDayPoint({
    required this.dateKey,
    required this.label,
    required this.psPiasters,
    required this.loungePiasters,
  });

  final String dateKey;
  final String label;
  final int psPiasters;
  final int loungePiasters;
  int get totalPiasters => psPiasters + loungePiasters;
}

class HomeTopItem {
  const HomeTopItem({
    required this.name,
    required this.qty,
    required this.revenuePiasters,
  });

  final String name;
  final int qty;
  final int revenuePiasters;
}

class HomeDebtor {
  const HomeDebtor({required this.name, required this.balancePiasters});
  final String name;
  final int balancePiasters;
}

class HomeDashboardState {
  const HomeDashboardState({
    this.isLoading = false,
    this.todayPsPiasters = 0,
    this.todayLoungePiasters = 0,
    this.todayExpensesPiasters = 0,
    this.todaySalariesPiasters = 0,
    this.runningDevices = 0,
    this.totalDevices = 0,
    this.lowTimeDevices = 0,
    this.openLoungeCount = 0,
    this.openLoungeTotalPiasters = 0,
    this.lowStockCount = 0,
    this.cashNetPiasters = 0,
    this.instapayNetPiasters = 0,
    this.walletNetPiasters = 0,
    this.creditIssuedPiasters = 0,
    this.last7Days = const <HomeDayPoint>[],
    this.topItems = const <HomeTopItem>[],
    this.topDebtors = const <HomeDebtor>[],
    this.errorMessage,
  });

  final bool isLoading;
  final int todayPsPiasters;
  final int todayLoungePiasters;
  final int todayExpensesPiasters;
  final int todaySalariesPiasters;
  final int runningDevices;
  final int totalDevices;
  final int lowTimeDevices;
  final int openLoungeCount;
  final int openLoungeTotalPiasters;
  final int lowStockCount;
  final int cashNetPiasters;
  final int instapayNetPiasters;
  final int walletNetPiasters;
  final int creditIssuedPiasters;
  final List<HomeDayPoint> last7Days;
  final List<HomeTopItem> topItems;
  final List<HomeDebtor> topDebtors;
  final String? errorMessage;

  int get todayRevenuePiasters => todayPsPiasters + todayLoungePiasters;
  int get todayNetProfitPiasters =>
      todayRevenuePiasters - todayExpensesPiasters - todaySalariesPiasters;
  int get freeDevices =>
      (totalDevices - runningDevices).clamp(0, totalDevices);
  int get totalLiquidNetPiasters =>
      cashNetPiasters + instapayNetPiasters + walletNetPiasters;
}

class HomeDashboardController extends Notifier<HomeDashboardState> {
  static const List<String> _weekdayAr = <String>[
    'اثن',
    'ثلا',
    'أرب',
    'خمي',
    'جمع',
    'سبت',
    'أحد',
  ];

  @override
  HomeDashboardState build() => const HomeDashboardState();

  AppDatabase get _db => ref.read(appDatabaseProvider);

  Future<void> refresh() async {
    final StaffSession? session = ref.read(activeStaffSessionProvider);
    if (session == null) return;
    state = HomeDashboardState(
      isLoading: true,
      todayPsPiasters: state.todayPsPiasters,
      todayLoungePiasters: state.todayLoungePiasters,
      todayExpensesPiasters: state.todayExpensesPiasters,
      todaySalariesPiasters: state.todaySalariesPiasters,
      runningDevices: state.runningDevices,
      totalDevices: state.totalDevices,
      lowTimeDevices: state.lowTimeDevices,
      openLoungeCount: state.openLoungeCount,
      openLoungeTotalPiasters: state.openLoungeTotalPiasters,
      lowStockCount: state.lowStockCount,
      cashNetPiasters: state.cashNetPiasters,
      instapayNetPiasters: state.instapayNetPiasters,
      walletNetPiasters: state.walletNetPiasters,
      creditIssuedPiasters: state.creditIssuedPiasters,
      last7Days: state.last7Days,
      topItems: state.topItems,
      topDebtors: state.topDebtors,
    );

    try {
      final String tid = session.tenantId;
      final DateTime nowUtc = DateTime.now().toUtc();
      final String todayKey = BusinessClock.businessDateKey(nowUtc);
      final DateTime todayStartUtc = DateTime(
        BusinessClock.toCairoWallTime(nowUtc).year,
        BusinessClock.toCairoWallTime(nowUtc).month,
        BusinessClock.toCairoWallTime(nowUtc).day,
      ).toUtc();

      // 1. Live Devices
      final List<QueryRow> devRows = await _db.customSelect(
        'SELECT d.id, s.status, s.start_time, s.prepaid_seconds '
        'FROM gaming_devices d '
        "LEFT JOIN sessions s ON s.gaming_device_id = d.id AND s.status = 'running' AND s.deleted_at IS NULL "
        'WHERE d.tenant_id = ? AND d.deleted_at IS NULL;',
        variables: <Variable<Object>>[Variable.withString(tid)],
      ).get();
      int running = 0;
      int lowTime = 0;
      for (final QueryRow r in devRows) {
        if (r.readNullable<String>('status') == 'running') {
          running++;
          final int prepaid = r.readNullable<int>('prepaid_seconds') ?? 0;
          final String? stRaw = r.readNullable<String>('start_time');
          if (prepaid > 0 && stRaw != null) {
            final DateTime? st = DateTime.tryParse(stRaw)?.toUtc();
            if (st != null && (prepaid - nowUtc.difference(st).inSeconds) < 300) {
              lowTime++;
            }
          }
        }
      }

      // 2. Live Open Lounge Invoices
      final QueryRow loungeRow = await _db.customSelect(
        'SELECT COUNT(*) AS cnt, COALESCE(SUM(total_piasters), 0) AS tot '
        "FROM lounge_invoices WHERE tenant_id = ? AND status = 'open' AND deleted_at IS NULL;",
        variables: <Variable<Object>>[Variable.withString(tid)],
      ).getSingle();

      // 3. Low Stock Raw Ingredients
      final QueryRow stockRow = await _db.customSelect(
        'SELECT COUNT(*) AS cnt FROM raw_ingredients '
        'WHERE tenant_id = ? AND deleted_at IS NULL AND is_active = 1 '
        'AND min_alert_qty_base > 0 AND stock_qty_base <= min_alert_qty_base;',
        variables: <Variable<Object>>[Variable.withString(tid)],
      ).getSingle();

      // 4. Today & 7-Day Revenue from daily_financial_summaries
      final List<HomeDayPoint> days = <HomeDayPoint>[];
      final Map<String, ({int ps, int lounge})> byDate = <String, ({int ps, int lounge})>{};
      final List<String> dateKeys = <String>[];
      for (int i = 6; i >= 0; i--) {
        final DateTime d = nowUtc.subtract(Duration(days: i));
        dateKeys.add(BusinessClock.businessDateKey(d));
      }
      final List<QueryRow> sumRows = await _db.customSelect(
        'SELECT summary_date, '
        'COALESCE(SUM(ps_revenue_piasters), 0) AS ps, '
        'COALESCE(SUM(lounge_revenue_piasters), 0) AS lg, '
        'COALESCE(SUM(expenses_piasters), 0) AS exp, '
        'COALESCE(SUM(salaries_piasters), 0) AS sal '
        'FROM daily_financial_summaries '
        'WHERE tenant_id = ? AND summary_date >= ? '
        'GROUP BY summary_date;',
        variables: <Variable<Object>>[
          Variable.withString(tid),
          Variable.withString(dateKeys.first),
        ],
      ).get();
      int todayPs = 0, todayLg = 0, todayExp = 0, todaySal = 0;
      for (final QueryRow r in sumRows) {
        final String dk = r.read<String>('summary_date');
        final int ps = r.read<int>('ps');
        final int lg = r.read<int>('lg');
        byDate[dk] = (ps: ps, lounge: lg);
        if (dk == todayKey) {
          todayPs = ps;
          todayLg = lg;
          todayExp = r.read<int>('exp');
          todaySal = r.read<int>('sal');
        }
      }
      for (int i = 6; i >= 0; i--) {
        final DateTime wall = BusinessClock.toCairoWallTime(
          nowUtc.subtract(Duration(days: i)),
        );
        final String dk = BusinessClock.businessDateKey(
          nowUtc.subtract(Duration(days: i)),
        );
        final val = byDate[dk] ?? (ps: 0, lounge: 0);
        days.add(
          HomeDayPoint(
            dateKey: dk,
            label: _weekdayAr[(wall.weekday - 1).clamp(0, 6)],
            psPiasters: val.ps,
            loungePiasters: val.lounge,
          ),
        );
      }

      // 5. Payment Channels since start of Cairo day
      final List<QueryRow> payRows = await _db.customSelect(
        'SELECT la.code AS code, '
        'COALESCE(SUM(jl.amount_piasters), 0) AS net_sum, '
        "COALESCE(SUM(CASE WHEN je.entry_kind = 'credit_sale' AND jl.amount_piasters > 0 THEN jl.amount_piasters ELSE 0 END), 0) AS credit_sum "
        'FROM journal_lines jl '
        'JOIN journal_entries je ON je.id = jl.journal_entry_id '
        'JOIN ledger_accounts la ON la.id = jl.account_id '
        'WHERE je.tenant_id = ? AND je.posted_at >= ? '
        'AND la.code IN (?, ?, ?, ?) GROUP BY la.code;',
        variables: <Variable<Object>>[
          Variable.withString(tid),
          Variable.withString(todayStartUtc.toIso8601String()),
          Variable.withString(LedgerAccountCodes.cashDrawer),
          Variable.withString(LedgerAccountCodes.instapay),
          Variable.withString(LedgerAccountCodes.vodafoneCash),
          Variable.withString(LedgerAccountCodes.customerReceivables),
        ],
      ).get();
      int cash = 0, insta = 0, wallet = 0, credit = 0;
      for (final QueryRow r in payRows) {
        final String c = r.read<String>('code');
        if (c == LedgerAccountCodes.cashDrawer) cash = r.read<int>('net_sum');
        if (c == LedgerAccountCodes.instapay) insta = r.read<int>('net_sum');
        if (c == LedgerAccountCodes.vodafoneCash) wallet = r.read<int>('net_sum');
        if (c == LedgerAccountCodes.customerReceivables) credit = r.read<int>('credit_sum');
      }

      // 6. Top 5 Selling Items (last 7 days across sessions + lounge)
      final DateTime weekAgoUtc = nowUtc.subtract(const Duration(days: 7));
      final List<QueryRow> topRows = await _db.customSelect(
        'SELECT name, SUM(q) AS tot_q, SUM(t) AS tot_rev FROM ('
        'SELECT item_name_snapshot AS name, qty AS q, total_piasters AS t '
        'FROM session_orders WHERE tenant_id = ? AND deleted_at IS NULL AND created_at >= ? '
        'UNION ALL '
        'SELECT item_name_snapshot AS name, qty AS q, total_piasters AS t '
        'FROM lounge_invoice_items WHERE tenant_id = ? AND deleted_at IS NULL AND created_at >= ?'
        ') GROUP BY name ORDER BY tot_rev DESC LIMIT 5;',
        variables: <Variable<Object>>[
          Variable.withString(tid),
          Variable.withString(weekAgoUtc.toIso8601String()),
          Variable.withString(tid),
          Variable.withString(weekAgoUtc.toIso8601String()),
        ],
      ).get();

      // 7. Top 3 Debtors
      final List<QueryRow> debtRows = await _db.customSelect(
        'SELECT name, balance_piasters FROM customers '
        'WHERE tenant_id = ? AND deleted_at IS NULL AND balance_piasters > 0 '
        'ORDER BY balance_piasters DESC LIMIT 3;',
        variables: <Variable<Object>>[Variable.withString(tid)],
      ).get();

      if (!ref.mounted) return;
      state = HomeDashboardState(
        isLoading: false,
        todayPsPiasters: todayPs,
        todayLoungePiasters: todayLg,
        todayExpensesPiasters: todayExp,
        todaySalariesPiasters: todaySal,
        runningDevices: running,
        totalDevices: devRows.length,
        lowTimeDevices: lowTime,
        openLoungeCount: loungeRow.read<int>('cnt'),
        openLoungeTotalPiasters: loungeRow.read<int>('tot'),
        lowStockCount: stockRow.read<int>('cnt'),
        cashNetPiasters: cash,
        instapayNetPiasters: insta,
        walletNetPiasters: wallet,
        creditIssuedPiasters: credit,
        last7Days: days,
        topItems: topRows
            .map(
              (r) => HomeTopItem(
                name: r.read<String>('name'),
                qty: r.read<int>('tot_q'),
                revenuePiasters: r.read<int>('tot_rev'),
              ),
            )
            .toList(growable: false),
        topDebtors: debtRows
            .map(
              (r) => HomeDebtor(
                name: r.read<String>('name'),
                balancePiasters: r.read<int>('balance_piasters'),
              ),
            )
            .toList(growable: false),
      );
    } on Exception catch (e) {
      if (ref.mounted) {
        state = HomeDashboardState(isLoading: false, errorMessage: '$e');
      }
    }
  }
}

final NotifierProvider<HomeDashboardController, HomeDashboardState>
homeDashboardProvider =
    NotifierProvider<HomeDashboardController, HomeDashboardState>(
      HomeDashboardController.new,
    );