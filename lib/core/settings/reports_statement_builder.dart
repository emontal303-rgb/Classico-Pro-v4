import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/settings/reports_models.dart';
import 'package:drift/drift.dart';

typedef _RawLine = ({
  String id,
  DateTime dt,
  String sec,
  String desc,
  String actor,
  String branch,
  int signed,
});

/// Builds a bounded chronological running-balance financial statement using
/// unified `processed_by_user_id` attribution across all 5 sections.
Future<({List<ReportStatementRowVm> rows, bool truncated})>
buildReportStatementRows(
  AppDatabase db,
  String tenantId,
  ReportFilter f,
  int maxRows,
) async {
  final List<UserRow> userRows = await (db.select(
    db.users,
  )..where(($UsersTable t) => t.tenantId.equals(tenantId))).get();
  final Map<String, String> staff = <String, String>{
    for (final UserRow u in userRows)
      u.id: u.displayName.trim().isNotEmpty ? u.displayName.trim() : u.username,
  };
  final List<BranchRow> branchRows = await (db.select(
    db.branches,
  )..where(($BranchesTable t) => t.tenantId.equals(tenantId))).get();
  final Map<String, String> branches = <String, String>{
    for (final BranchRow b in branchRows) b.id: b.name,
  };

  final List<_RawLine> raw = <_RawLine>[];
  if (f.section == 'all' || f.section == 'devices') {
    final List<SessionRow> sessions = await (db.select(db.sessions)
          ..where(($SessionsTable t) {
            Expression<bool> p =
                t.tenantId.equals(tenantId) &
                t.deletedAt.isNull() &
                t.status.equals('closed');
            if (f.branchId != null) p = p & t.branchId.equals(f.branchId!);
            if (f.staffUserId != null) p = p & t.processedByUserId.equals(f.staffUserId!);
            if (f.pricingGroup != 'all') p = p & t.pricingTypeName.equals(f.pricingGroup);
            if (f.fromUtc != null) p = p & t.createdAt.isBiggerOrEqualValue(f.fromUtc!.toUtc());
            if (f.toUtc != null) p = p & t.createdAt.isSmallerThanValue(f.toUtc!.toUtc());
            return p;
          })
          ..orderBy(<OrderingTerm Function($SessionsTable)>[(t) => OrderingTerm.desc(t.createdAt)])
          ..limit(maxRows))
        .get();
    for (final SessionRow s in sessions) {
      raw.add((
        id: s.id,
        dt: s.endTimeUtc ?? s.createdAt,
        sec: 'أجهزة',
        desc: '${s.gamingDeviceName} (${s.pricingTypeName})',
        actor: staff[s.processedByUserId] ?? '—',
        branch: branches[s.branchId] ?? 'الرئيسي',
        signed: s.totalPiasters,
      ));
    }
  }
  if (f.section == 'all' || f.section == 'lounge') {
    final List<LoungeInvoiceRow> lounge = await (db.select(db.loungeInvoices)
          ..where(($LoungeInvoicesTable t) {
            Expression<bool> p =
                t.tenantId.equals(tenantId) &
                t.deletedAt.isNull() &
                t.status.equals('closed') &
                t.paymentStatus.equals('credit').not();
            if (f.branchId != null) p = p & t.branchId.equals(f.branchId!);
            if (f.staffUserId != null) p = p & t.processedByUserId.equals(f.staffUserId!);
            if (f.fromUtc != null) p = p & t.createdAt.isBiggerOrEqualValue(f.fromUtc!.toUtc());
            if (f.toUtc != null) p = p & t.createdAt.isSmallerThanValue(f.toUtc!.toUtc());
            return p;
          })
          ..orderBy(<OrderingTerm Function($LoungeInvoicesTable)>[(t) => OrderingTerm.desc(t.createdAt)])
          ..limit(maxRows))
        .get();
    for (final LoungeInvoiceRow l in lounge) {
      raw.add((
        id: l.id,
        dt: l.closedAt ?? l.createdAt,
        sec: 'صالة',
        desc: l.tableLabel,
        actor: staff[l.processedByUserId] ?? '—',
        branch: branches[l.branchId] ?? 'الرئيسي',
        signed: l.totalPiasters,
      ));
    }
  }
  if (f.section == 'all' || f.section == 'credit') {
    final List<CustomerLedgerRow> ledger = await (db.select(db.customerLedger)
          ..where(($CustomerLedgerTable t) {
            Expression<bool> p = t.tenantId.equals(tenantId) & t.entryType.equals('payment');
            if (f.branchId != null) p = p & t.branchId.equals(f.branchId!);
            if (f.staffUserId != null) p = p & t.processedByUserId.equals(f.staffUserId!);
            if (f.fromUtc != null) p = p & t.postedAt.isBiggerOrEqualValue(f.fromUtc!.toUtc());
            if (f.toUtc != null) p = p & t.postedAt.isSmallerThanValue(f.toUtc!.toUtc());
            return p;
          })
          ..orderBy(<OrderingTerm Function($CustomerLedgerTable)>[(t) => OrderingTerm.desc(t.postedAt)])
          ..limit(maxRows))
        .get();
    for (final CustomerLedgerRow c in ledger) {
      raw.add((
        id: c.id,
        dt: c.postedAt,
        sec: 'مديونية',
        desc: c.description,
        actor: staff[c.processedByUserId] ?? '—',
        branch: branches[f.branchId] ?? 'الرئيسي',
        signed: c.amountPiasters.abs(),
      ));
    }
  }
  if (f.section == 'all' || f.section == 'expenses') {
    final List<ExpenseRow> exps = await (db.select(db.expenses)
          ..where(($ExpensesTable t) {
            Expression<bool> p = t.tenantId.equals(tenantId) & t.deletedAt.isNull() & t.isVoided.equals(false);
            if (f.branchId != null) p = p & t.branchId.equals(f.branchId!);
            if (f.staffUserId != null) p = p & t.processedByUserId.equals(f.staffUserId!);
            if (f.fromUtc != null) p = p & t.occurredAt.isBiggerOrEqualValue(f.fromUtc!.toUtc());
            if (f.toUtc != null) p = p & t.occurredAt.isSmallerThanValue(f.toUtc!.toUtc());
            return p;
          })
          ..orderBy(<OrderingTerm Function($ExpensesTable)>[(t) => OrderingTerm.desc(t.occurredAt)])
          ..limit(maxRows))
        .get();
    for (final ExpenseRow e in exps) {
      raw.add((
        id: e.id,
        dt: e.occurredAt,
        sec: 'مصروف',
        desc: e.notes.isEmpty ? e.category : e.notes,
        actor: staff[e.processedByUserId] ?? '—',
        branch: branches[e.branchId] ?? 'الرئيسي',
        signed: -e.amountPiasters,
      ));
    }
  }
  if (f.section == 'all' || f.section == 'salaries') {
    final List<SalaryRecordRow> sals = await (db.select(db.salaryRecords)
          ..where(($SalaryRecordsTable t) {
            Expression<bool> p = t.tenantId.equals(tenantId) & t.deletedAt.isNull() & t.isVoided.equals(false);
            if (f.branchId != null) p = p & t.branchId.equals(f.branchId!);
            if (f.staffUserId != null) p = p & t.processedByUserId.equals(f.staffUserId!);
            if (f.fromUtc != null) p = p & t.occurredAt.isBiggerOrEqualValue(f.fromUtc!.toUtc());
            if (f.toUtc != null) p = p & t.occurredAt.isSmallerThanValue(f.toUtc!.toUtc());
            return p;
          })
          ..orderBy(<OrderingTerm Function($SalaryRecordsTable)>[(t) => OrderingTerm.desc(t.occurredAt)])
          ..limit(maxRows))
        .get();
    for (final SalaryRecordRow s in sals) {
      raw.add((
        id: s.id,
        dt: s.occurredAt,
        sec: 'موظف',
        desc: s.notes.isEmpty ? s.recordType : s.notes,
        actor: staff[s.processedByUserId] ?? '—',
        branch: branches[s.branchId] ?? 'الرئيسي',
        signed: -s.amountPiasters,
      ));
    }
  }

  final bool truncated = raw.length > maxRows;
  raw.sort((_RawLine a, _RawLine b) => a.dt.compareTo(b.dt));
  final List<_RawLine> slice = truncated ? raw.sublist(raw.length - maxRows) : raw;
  int running = 0;
  final List<ReportStatementRowVm> out = <ReportStatementRowVm>[];
  for (final _RawLine item in slice) {
    running += item.signed;
    out.add(
      ReportStatementRowVm(
        id: item.id,
        occurredAtUtc: item.dt,
        sectionLabel: item.sec,
        description: item.desc,
        actorName: item.actor,
        branchName: item.branch,
        signedAmountPiasters: item.signed,
        runningBalancePiasters: running,
      ),
    );
  }
  return (rows: out.reversed.toList(growable: false), truncated: truncated);
}
