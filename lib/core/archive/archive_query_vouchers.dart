import 'package:classico_pro/core/archive/archive_models.dart';
import 'package:classico_pro/core/archive/archive_query_operations.dart';
import 'package:classico_pro/core/archive/archive_sql_escape.dart';
import 'package:classico_pro/core/catalog/expense_category_catalog.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:drift/drift.dart';

Future<ArchivePageResult> fetchArchiveExpenses(
  AppDatabase db,
  String tenantId,
  ArchiveFilter filter,
  ArchiveKeysetCursor? cursor,
  int pageSize,
  Map<String, String> staffNames,
  Map<String, String> branchNames,
) async {
  final String q = filter.search.trim().toLowerCase();
  final List<ExpenseRow> rows =
      await (db.select(db.expenses)
            ..where(($ExpensesTable t) {
              Expression<bool> p =
                  t.tenantId.equals(tenantId) & t.deletedAt.isNull();
              if (filter.branchId != null) {
                p = p & t.branchId.equals(filter.branchId!);
              }
              if (filter.staffUserId != null) {
                p = p & t.processedByUserId.equals(filter.staffUserId!);
              }
              if (filter.fromUtc != null) {
                p = p & t.occurredAt.isBiggerOrEqualValue(filter.fromUtc!.toUtc());
              }
              if (filter.toUtc != null) {
                p = p & t.occurredAt.isSmallerThanValue(filter.toUtc!.toUtc());
              }
              if (q.isNotEmpty) {
                final String esc = '%${escapeSqlLike(q)}%';
                p =
                    p &
                    (t.notes.lower().like(esc, escapeChar: r'\') |
                        t.category.lower().like(esc, escapeChar: r'\'));
              }
              if (cursor != null) {
                final DateTime cts = cursor.timestampUtc.toUtc();
                p =
                    p &
                    (t.occurredAt.isSmallerThanValue(cts) |
                        (t.occurredAt.equals(cts) &
                            t.id.isSmallerThanValue(cursor.id)));
              }
              return p;
            })
            ..orderBy(<OrderingTerm Function($ExpensesTable)>[
              ($ExpensesTable t) => OrderingTerm.desc(t.occurredAt),
              ($ExpensesTable t) => OrderingTerm.desc(t.id),
            ])
            ..limit(pageSize + 1))
          .get();

  final bool hasMore = rows.length > pageSize;
  final List<ExpenseRow> pageRows = hasMore ? rows.sublist(0, pageSize) : rows;
  return ArchivePageResult(
    items: pageRows
        .map(
          (ExpenseRow e) => ArchiveItemVm(
            id: e.id,
            tab: ArchiveTab.expenses,
            occurredAtUtc: e.occurredAt,
            title: ExpenseCategoryCatalog.byKey(e.category).label,
            subtitle: e.notes.isEmpty ? 'بدون ملاحظات' : e.notes,
            branchName: branchNames[e.branchId] ?? 'الرئيسي',
            actorName: staffNames[e.processedByUserId] ?? '—',
            amountPiasters: e.amountPiasters,
            isPositive: false,
            badgeLabel: e.isVoided ? 'ملغى' : 'مصروف',
            isVoided: e.isVoided,
            canReverse: !e.isVoided,
            sourceEntityId: e.id,
          ),
        )
        .toList(growable: false),
    hasMore: hasMore,
    nextCursor: hasMore
        ? ArchiveKeysetCursor(
            timestampUtc: pageRows.last.occurredAt,
            id: pageRows.last.id,
          )
        : null,
  );
}

Future<ArchivePageResult> fetchArchiveSalaries(
  AppDatabase db,
  String tenantId,
  ArchiveFilter filter,
  ArchiveKeysetCursor? cursor,
  int pageSize,
  Map<String, String> staffNames,
  Map<String, String> branchNames,
) async {
  final String q = filter.search.trim().toLowerCase();
  final List<SalaryRecordRow> rows =
      await (db.select(db.salaryRecords)
            ..where(($SalaryRecordsTable t) {
              Expression<bool> p =
                  t.tenantId.equals(tenantId) & t.deletedAt.isNull();
              if (filter.branchId != null) {
                p = p & t.branchId.equals(filter.branchId!);
              }
              if (filter.staffUserId != null) {
                p = p & t.processedByUserId.equals(filter.staffUserId!);
              }
              if (filter.fromUtc != null) {
                p = p & t.occurredAt.isBiggerOrEqualValue(filter.fromUtc!.toUtc());
              }
              if (filter.toUtc != null) {
                p = p & t.occurredAt.isSmallerThanValue(filter.toUtc!.toUtc());
              }
              if (q.isNotEmpty) {
                final String esc = '%${escapeSqlLike(q)}%';
                p = p & t.notes.lower().like(esc, escapeChar: r'\');
              }
              if (cursor != null) {
                final DateTime cts = cursor.timestampUtc.toUtc();
                p =
                    p &
                    (t.occurredAt.isSmallerThanValue(cts) |
                        (t.occurredAt.equals(cts) &
                            t.id.isSmallerThanValue(cursor.id)));
              }
              return p;
            })
            ..orderBy(<OrderingTerm Function($SalaryRecordsTable)>[
              ($SalaryRecordsTable t) => OrderingTerm.desc(t.occurredAt),
              ($SalaryRecordsTable t) => OrderingTerm.desc(t.id),
            ])
            ..limit(pageSize + 1))
          .get();

  final bool hasMore = rows.length > pageSize;
  final List<SalaryRecordRow> pageRows = hasMore
      ? rows.sublist(0, pageSize)
      : rows;
  return ArchivePageResult(
    items: pageRows
        .map(
          (SalaryRecordRow s) => ArchiveItemVm(
            id: s.id,
            tab: ArchiveTab.salaries,
            occurredAtUtc: s.occurredAt,
            title: staffNames[s.employeeUserId] ?? 'موظف',
            subtitle: s.notes.isEmpty
                ? archiveSalaryTypeLabel(s.recordType)
                : s.notes,
            branchName: branchNames[s.branchId] ?? 'الرئيسي',
            actorName: staffNames[s.processedByUserId] ?? '—',
            amountPiasters: s.amountPiasters,
            isPositive: false,
            badgeLabel: s.isVoided
                ? 'ملغى'
                : archiveSalaryTypeLabel(s.recordType),
            isVoided: s.isVoided,
            canReverse: !s.isVoided,
            sourceEntityId: s.id,
          ),
        )
        .toList(growable: false),
    hasMore: hasMore,
    nextCursor: hasMore
        ? ArchiveKeysetCursor(
            timestampUtc: pageRows.last.occurredAt,
            id: pageRows.last.id,
          )
        : null,
  );
}

Future<ArchivePageResult> fetchArchiveTournaments(
  AppDatabase db,
  String tenantId,
  ArchiveFilter filter,
  ArchiveKeysetCursor? cursor,
  int pageSize,
  Map<String, String> staffNames,
  Map<String, String> branchNames,
) async {
  final String q = filter.search.trim().toLowerCase();
  final List<TournamentRow> tourns = await (db.select(
    db.tournaments,
  )..where(($TournamentsTable t) => t.tenantId.equals(tenantId))).get();
  final List<TournamentPlayerRow> players = await (db.select(
    db.tournamentPlayers,
  )..where(($TournamentPlayersTable t) => t.tenantId.equals(tenantId))).get();
  final Map<String, TournamentRow> tournById = <String, TournamentRow>{
    for (final TournamentRow tr in tourns) tr.id: tr,
  };
  final Map<String, TournamentPlayerRow> playerById =
      <String, TournamentPlayerRow>{
        for (final TournamentPlayerRow pl in players) pl.id: pl,
      };
  final List<String> branchTournIds = filter.branchId == null
      ? const <String>[]
      : tourns
            .where((TournamentRow tr) => tr.branchId == filter.branchId)
            .map((TournamentRow tr) => tr.id)
            .toList(growable: false);
  if (filter.branchId != null && branchTournIds.isEmpty) {
    return const ArchivePageResult(items: <ArchiveItemVm>[], hasMore: false);
  }
  final Set<String> matchingPlayerIds = q.isEmpty
      ? const <String>{}
      : players
            .where(
              (TournamentPlayerRow pl) =>
                  pl.fullName.toLowerCase().contains(q) ||
                  pl.nickname.toLowerCase().contains(q),
            )
            .map((TournamentPlayerRow pl) => pl.id)
            .toSet();
  final Set<String> matchingTournIds = q.isEmpty
      ? const <String>{}
      : tourns
            .where((TournamentRow tr) => tr.title.toLowerCase().contains(q))
            .map((TournamentRow tr) => tr.id)
            .toSet();

  final List<TournamentPaymentRow> rows =
      await (db.select(db.tournamentPayments)
            ..where(($TournamentPaymentsTable t) {
              Expression<bool> p = t.tenantId.equals(tenantId);
              if (filter.branchId != null) {
                p = p & t.tournamentId.isIn(branchTournIds);
              }
              if (q.isNotEmpty) {
                final Expression<bool>? pMatch = matchingPlayerIds.isNotEmpty
                    ? t.playerId.isIn(matchingPlayerIds)
                    : null;
                final Expression<bool>? tMatch = matchingTournIds.isNotEmpty
                    ? t.tournamentId.isIn(matchingTournIds)
                    : null;
                if (pMatch != null && tMatch != null) {
                  p = p & (pMatch | tMatch);
                } else if (pMatch != null) {
                  p = p & pMatch;
                } else if (tMatch != null) {
                  p = p & tMatch;
                } else {
                  p = p & const Constant<bool>(false);
                }
              }
              if (filter.staffUserId != null) {
                p = p & t.processedByUserId.equals(filter.staffUserId!);
              }
              if (filter.fromUtc != null) {
                p = p & t.occurredAt.isBiggerOrEqualValue(filter.fromUtc!.toUtc());
              }
              if (filter.toUtc != null) {
                p = p & t.occurredAt.isSmallerThanValue(filter.toUtc!.toUtc());
              }
              if (cursor != null) {
                final DateTime cts = cursor.timestampUtc.toUtc();
                p =
                    p &
                    (t.occurredAt.isSmallerThanValue(cts) |
                        (t.occurredAt.equals(cts) &
                            t.id.isSmallerThanValue(cursor.id)));
              }
              return p;
            })
            ..orderBy(<OrderingTerm Function($TournamentPaymentsTable)>[
              ($TournamentPaymentsTable t) => OrderingTerm.desc(t.occurredAt),
              ($TournamentPaymentsTable t) => OrderingTerm.desc(t.id),
            ])
            ..limit(pageSize + 1))
          .get();

  final bool hasMore = rows.length > pageSize;
  final List<TournamentPaymentRow> pageRows = hasMore
      ? rows.sublist(0, pageSize)
      : rows;
  return ArchivePageResult(
    items: pageRows.map((TournamentPaymentRow tp) {
      final TournamentPlayerRow? pl = playerById[tp.playerId];
      final TournamentRow? tr = tournById[tp.tournamentId];
      return ArchiveItemVm(
        id: tp.id,
        tab: ArchiveTab.tournaments,
        occurredAtUtc: tp.occurredAt,
        title: pl == null ? 'لاعب' : '${pl.fullName} (${pl.nickname})',
        subtitle: tr?.title ?? 'بطولة',
        branchName: branchNames[tr?.branchId] ?? 'الرئيسي',
        actorName: staffNames[tp.processedByUserId] ?? '—',
        amountPiasters: tp.amountPiasters.abs(),
        isPositive: tp.amountPiasters > 0,
        badgeLabel: tp.method == 'refund' ? 'مرتجع' : 'اشتراك بطولة',
        sourceEntityId: tp.id,
      );
    }).toList(growable: false),
    hasMore: hasMore,
    nextCursor: hasMore
        ? ArchiveKeysetCursor(
            timestampUtc: pageRows.last.occurredAt,
            id: pageRows.last.id,
          )
        : null,
  );
}
