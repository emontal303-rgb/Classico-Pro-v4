import 'package:classico_pro/core/accounting/business_clock.dart';
import 'package:classico_pro/core/archive/archive_models.dart';
import 'package:classico_pro/core/archive/archive_query_operations.dart';
import 'package:classico_pro/core/archive/archive_query_vouchers.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:drift/drift.dart';

/// Fast Keyset-paginated archive queries across all 7 tabs (`devices`, `lounge`,
/// `customers`, `expenses`, `salaries`, `tournaments`, `global`).
class ArchiveQueryService {
  const ArchiveQueryService(this.db);

  final AppDatabase db;

  Future<ArchivePageResult> fetchPage({
    required String tenantId,
    required ArchiveTab tab,
    required ArchiveFilter filter,
    ArchiveKeysetCursor? cursor,
    int pageSize = 50,
  }) async {
    final Map<String, String> staffNames = await _loadStaffNames(tenantId);
    final Map<String, String> branchNames = await _loadBranchNames(tenantId);

    return switch (tab) {
      ArchiveTab.devices => fetchArchiveDevices(db, tenantId, filter, cursor, pageSize, staffNames, branchNames),
      ArchiveTab.lounge => fetchArchiveLounge(db, tenantId, filter, cursor, pageSize, staffNames, branchNames),
      ArchiveTab.customers => fetchArchiveCustomers(db, tenantId, filter, cursor, pageSize, staffNames, branchNames),
      ArchiveTab.expenses => fetchArchiveExpenses(db, tenantId, filter, cursor, pageSize, staffNames, branchNames),
      ArchiveTab.salaries => fetchArchiveSalaries(db, tenantId, filter, cursor, pageSize, staffNames, branchNames),
      ArchiveTab.tournaments => fetchArchiveTournaments(db, tenantId, filter, cursor, pageSize, staffNames, branchNames),
      ArchiveTab.global => _fetchGlobal(tenantId, filter, cursor, pageSize, staffNames, branchNames),
    };
  }

  Future<ArchivePageResult> _fetchGlobal(
    String tenantId,
    ArchiveFilter filter,
    ArchiveKeysetCursor? cursor,
    int pageSize,
    Map<String, String> staffNames,
    Map<String, String> branchNames,
  ) async {
    final String sec = filter.globalSection;
    final List<ArchiveItemVm> merged = <ArchiveItemVm>[];
    if (sec == 'all' || sec == 'devices') {
      merged.addAll((await fetchArchiveDevices(db, tenantId, filter, cursor, pageSize, staffNames, branchNames)).items);
    }
    if (sec == 'all' || sec == 'lounge') {
      merged.addAll((await fetchArchiveLounge(db, tenantId, filter, cursor, pageSize, staffNames, branchNames)).items);
    }
    if (sec == 'all' || sec == 'customers') {
      merged.addAll((await fetchArchiveCustomers(db, tenantId, filter, cursor, pageSize, staffNames, branchNames)).items);
    }
    if (sec == 'all' || sec == 'expenses') {
      merged.addAll((await fetchArchiveExpenses(db, tenantId, filter, cursor, pageSize, staffNames, branchNames)).items);
    }
    if (sec == 'all' || sec == 'salaries') {
      merged.addAll((await fetchArchiveSalaries(db, tenantId, filter, cursor, pageSize, staffNames, branchNames)).items);
    }
    if (sec == 'all' || sec == 'tournaments') {
      merged.addAll((await fetchArchiveTournaments(db, tenantId, filter, cursor, pageSize, staffNames, branchNames)).items);
    }
    merged.sort((ArchiveItemVm a, ArchiveItemVm b) {
      final int cmp = b.occurredAtUtc.compareTo(a.occurredAtUtc);
      return cmp != 0 ? cmp : b.id.compareTo(a.id);
    });
    final bool hasMore = merged.length > pageSize;
    final List<ArchiveItemVm> pageItems = hasMore ? merged.sublist(0, pageSize) : merged;
    final ({int totalIn, int totalOut}) totals = await _sumGlobalRollups(tenantId, filter);
    return ArchivePageResult(
      items: pageItems,
      hasMore: hasMore,
      nextCursor: hasMore
          ? ArchiveKeysetCursor(timestampUtc: pageItems.last.occurredAtUtc, id: pageItems.last.id)
          : null,
      globalInPiasters: totals.totalIn,
      globalOutPiasters: totals.totalOut,
      globalNetPiasters: totals.totalIn - totals.totalOut,
    );
  }

  Future<({int totalIn, int totalOut})> _sumGlobalRollups(
    String tenantId,
    ArchiveFilter filter,
  ) async {
    final List<String> where = <String>['tenant_id = ?'];
    final List<Variable<Object>> vars = <Variable<Object>>[
      Variable.withString(tenantId),
    ];
    if (filter.branchId != null) {
      where.add('branch_id = ?');
      vars.add(Variable.withString(filter.branchId!));
    }
    if (filter.fromUtc != null) {
      where.add('summary_date >= ?');
      vars.add(Variable.withString(BusinessClock.businessDateKey(filter.fromUtc!)));
    }
    if (filter.toUtc != null) {
      where.add('summary_date < ?');
      vars.add(Variable.withString(BusinessClock.businessDateKey(filter.toUtc!)));
    }
    // Accrual basis: NEVER add `credit_collected_piasters` onto `ps+lounge+tourn`
    // (credit sales are already recorded in revenue when invoiced!).
    final QueryRow r = await db
        .customSelect(
          'SELECT '
          'COALESCE(SUM(ps_revenue_piasters + lounge_revenue_piasters + tournament_revenue_piasters), 0) AS total_in, '
          'COALESCE(SUM(cogs_piasters + expenses_piasters + salaries_piasters + waste_piasters), 0) AS total_out, '
          'COALESCE(SUM(net_profit_piasters), 0) AS net_profit '
          'FROM daily_financial_summaries WHERE ${where.join(' AND ')};',
          variables: vars,
        )
        .getSingle();
    return (totalIn: r.read<int>('total_in'), totalOut: r.read<int>('total_out'));
  }

  Future<Map<String, String>> _loadStaffNames(String tenantId) async {
    final List<UserRow> rows = await (db.select(db.users)
          ..where(($UsersTable t) => t.tenantId.equals(tenantId)))
        .get();
    return <String, String>{
      for (final UserRow u in rows)
        u.id: u.displayName.trim().isNotEmpty ? u.displayName.trim() : u.username,
    };
  }

  Future<Map<String, String>> _loadBranchNames(String tenantId) async {
    final List<BranchRow> rows = await (db.select(db.branches)
          ..where(($BranchesTable t) => t.tenantId.equals(tenantId)))
        .get();
    return <String, String>{for (final BranchRow b in rows) b.id: b.name};
  }

}
