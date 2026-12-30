import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/tables/accounting_and_hr_tables.dart';
import 'package:classico_pro/core/database/tables/inventory_and_lounge_tables.dart';
import 'package:classico_pro/core/database/tables/tenant_and_device_tables.dart';
import 'package:classico_pro/core/database/tables/tournaments_and_licensing_tables.dart';
import 'package:drift/drift.dart';

part 'accounting_dao.g.dart';

/// Tenant-scoped data access for double-entry accounting, daily rollups,
/// customer ledger, expenses, salaries, and immutable audit logs.
@DriftAccessor(
  tables: <Type>[
    LedgerAccounts,
    JournalEntries,
    JournalLines,
    DailyFinancialSummaries,
    CustomerLedger,
    Customers,
    Expenses,
    SalaryRecords,
    AuditLogs,
    Users,
    Branches,
  ],
)
class AccountingDao extends DatabaseAccessor<AppDatabase>
    with _$AccountingDaoMixin {
  AccountingDao(super.attachedDatabase);

  Future<bool> userExistsInTenant(String tenantId, String userId) async {
    final TypedResult? row = await (selectOnly(users)
          ..addColumns(<Expression<Object>>[users.id])
          ..where(
            users.tenantId.equals(tenantId) &
                users.id.equals(userId) &
                users.deletedAt.isNull(),
          )
          ..limit(1))
        .getSingleOrNull();
    return row != null;
  }

  Future<bool> branchExistsInTenant(String tenantId, String branchId) async {
    final TypedResult? row = await (selectOnly(branches)
          ..addColumns(<Expression<Object>>[branches.id])
          ..where(
            branches.tenantId.equals(tenantId) &
                branches.id.equals(branchId) &
                branches.deletedAt.isNull(),
          )
          ..limit(1))
        .getSingleOrNull();
    return row != null;
  }

  Future<List<LedgerAccountRow>> listAccounts(String tenantId) {
    return (select(ledgerAccounts)
          ..where(
            ($LedgerAccountsTable t) =>
                t.tenantId.equals(tenantId) & t.deletedAt.isNull(),
          )
          ..orderBy(<OrderClauseGenerator<$LedgerAccountsTable>>[
            ($LedgerAccountsTable t) => OrderingTerm.asc(t.code),
          ]))
        .get();
  }

  Future<LedgerAccountRow?> findAccountByCode(String tenantId, String code) {
    return (select(ledgerAccounts)
          ..where(
            ($LedgerAccountsTable t) =>
                t.tenantId.equals(tenantId) &
                t.code.equals(code) &
                t.deletedAt.isNull(),
          ))
        .getSingleOrNull();
  }

  Future<void> insertAccount(LedgerAccountsCompanion row) =>
      into(ledgerAccounts).insert(row, mode: InsertMode.insertOrIgnore);

  Future<void> insertJournalEntry(JournalEntriesCompanion entry) =>
      into(journalEntries).insert(entry);

  Future<void> insertJournalLines(List<JournalLinesCompanion> lines) async {
    await batch((Batch b) {
      b.insertAll(journalLines, lines);
    });
  }

  Future<JournalEntryRow?> getJournalEntry(String tenantId, String entryId) {
    return (select(journalEntries)
          ..where(
            ($JournalEntriesTable t) =>
                t.tenantId.equals(tenantId) & t.id.equals(entryId),
          ))
        .getSingleOrNull();
  }

  Future<List<JournalLineRow>> getJournalLines(
    String tenantId,
    String entryId,
  ) {
    return (select(journalLines)
          ..where(
            ($JournalLinesTable t) =>
                t.tenantId.equals(tenantId) & t.journalEntryId.equals(entryId),
          ))
        .get();
  }

  Future<JournalEntryRow?> findReversalOfJournalEntry(
    String tenantId,
    String originalEntryId,
  ) {
    return (select(journalEntries)
          ..where(
            ($JournalEntriesTable t) =>
                t.tenantId.equals(tenantId) &
                t.reversalOfId.equals(originalEntryId),
          ))
        .getSingleOrNull();
  }

  Future<int> sumAccountPiasters({
    required String tenantId,
    required String accountCode,
    DateTime? fromUtc,
    DateTime? toUtc,
  }) async {
    final LedgerAccountRow? account = await findAccountByCode(
      tenantId,
      accountCode,
    );
    if (account == null) return 0;

    final JoinedSelectStatement<HasResultSet, dynamic> query =
        select(journalLines).join(<Join<HasResultSet, dynamic>>[
          innerJoin(
            journalEntries,
            journalEntries.id.equalsExp(journalLines.journalEntryId) &
                journalEntries.tenantId.equals(tenantId),
          ),
        ]);
    Expression<bool> predicate =
        journalLines.tenantId.equals(tenantId) &
        journalLines.accountId.equals(account.id);
    if (fromUtc != null) {
      predicate =
          predicate & journalEntries.postedAt.isBiggerOrEqualValue(fromUtc.toUtc());
    }
    if (toUtc != null) {
      predicate =
          predicate & journalEntries.postedAt.isSmallerThanValue(toUtc.toUtc());
    }
    query.where(predicate);

    final List<TypedResult> rows = await query.get();
    int total = 0;
    for (final TypedResult row in rows) {
      total += row.readTable(journalLines).amountPiasters;
    }
    return total;
  }

  /// Single-query (zero N+1!) credit collection sum strictly from
  /// `customer_payment` entries and their reversals on account `1200`.
  Future<int> sumCreditCollectionsPiasters({
    required String tenantId,
    required String arAccountCode,
    DateTime? fromUtc,
    DateTime? toUtc,
  }) async {
    final LedgerAccountRow? arAccount = await findAccountByCode(
      tenantId,
      arAccountCode,
    );
    if (arAccount == null) return 0;

    final $JournalEntriesTable origAlias = alias(journalEntries, 'orig_entry');
    final JoinedSelectStatement<HasResultSet, dynamic> query =
        select(journalLines).join(<Join<HasResultSet, dynamic>>[
          innerJoin(
            journalEntries,
            journalEntries.id.equalsExp(journalLines.journalEntryId) &
                journalEntries.tenantId.equals(tenantId),
          ),
          leftOuterJoin(
            origAlias,
            origAlias.id.equalsExp(journalEntries.reversalOfId) &
                origAlias.tenantId.equals(tenantId),
          ),
        ]);

    Expression<bool> predicate =
        journalLines.tenantId.equals(tenantId) &
        journalLines.accountId.equals(arAccount.id) &
        (journalEntries.entryKind.equals('customer_payment') |
            (journalEntries.entryKind.equals('reversal') &
                origAlias.entryKind.equals('customer_payment')));
    if (fromUtc != null) {
      predicate =
          predicate & journalEntries.postedAt.isBiggerOrEqualValue(fromUtc.toUtc());
    }
    if (toUtc != null) {
      predicate =
          predicate & journalEntries.postedAt.isSmallerThanValue(toUtc.toUtc());
    }
    query.where(predicate);

    final List<TypedResult> rows = await query.get();
    int collected = 0;
    for (final TypedResult row in rows) {
      collected += -row.readTable(journalLines).amountPiasters;
    }
    return collected;
  }

  Future<DailyFinancialSummaryRow?> getDailySummary({
    required String tenantId,
    required String? branchId,
    required String summaryDate,
  }) {
    final Expression<bool> branchCond = branchId == null
        ? dailyFinancialSummaries.branchId.isNull()
        : dailyFinancialSummaries.branchId.equals(branchId);
    return (select(dailyFinancialSummaries)
          ..where(
            ($DailyFinancialSummariesTable t) =>
                t.tenantId.equals(tenantId) &
                branchCond &
                t.summaryDate.equals(summaryDate),
          ))
        .getSingleOrNull();
  }

  Future<void> insertDailySummary(DailyFinancialSummariesCompanion row) =>
      into(dailyFinancialSummaries).insert(row);

  Future<void> updateDailySummary(
    String tenantId,
    String id,
    DailyFinancialSummariesCompanion patch,
  ) {
    return (update(dailyFinancialSummaries)
          ..where(
            ($DailyFinancialSummariesTable t) =>
                t.tenantId.equals(tenantId) & t.id.equals(id),
          ))
        .write(patch);
  }

  Future<void> insertCustomerLedger(CustomerLedgerCompanion row) =>
      into(customerLedger).insert(row);

  Future<CustomerLedgerRow?> getCustomerLedgerEntry(
    String tenantId,
    String id,
  ) {
    return (select(customerLedger)
          ..where(
            ($CustomerLedgerTable t) =>
                t.tenantId.equals(tenantId) & t.id.equals(id),
          ))
        .getSingleOrNull();
  }

  Future<CustomerLedgerRow?> findReversalOfCustomerLedger(
    String tenantId,
    String originalId,
  ) {
    return (select(customerLedger)
          ..where(
            ($CustomerLedgerTable t) =>
                t.tenantId.equals(tenantId) &
                t.reversalOfId.equals(originalId),
          ))
        .getSingleOrNull();
  }

  Future<List<CustomerLedgerRow>> getCustomerLedgerHistory(
    String tenantId,
    String customerId, {
    int limit = 50,
    DateTime? beforePostedAt,
    String? beforeId,
  }) {
    final SimpleSelectStatement<$CustomerLedgerTable, CustomerLedgerRow> q =
        select(customerLedger)
          ..where(($CustomerLedgerTable t) {
            Expression<bool> p =
                t.tenantId.equals(tenantId) & t.customerId.equals(customerId);
            if (beforePostedAt != null && beforeId != null) {
              p =
                  p &
                  (t.postedAt.isSmallerThanValue(beforePostedAt.toUtc()) |
                      (t.postedAt.equals(beforePostedAt.toUtc()) &
                          t.id.isSmallerThanValue(beforeId)));
            }
            return p;
          })
          ..orderBy(<OrderClauseGenerator<$CustomerLedgerTable>>[
            ($CustomerLedgerTable t) => OrderingTerm.desc(t.postedAt),
            ($CustomerLedgerTable t) => OrderingTerm.desc(t.id),
          ])
          ..limit(limit);
    return q.get();
  }

  Future<void> insertExpense(ExpensesCompanion row) =>
      into(expenses).insert(row);

  Future<ExpenseRow?> getExpense(String tenantId, String id) {
    return (select(expenses)
          ..where(
            ($ExpensesTable t) => t.tenantId.equals(tenantId) & t.id.equals(id),
          ))
        .getSingleOrNull();
  }

  Future<void> markExpenseVoided(
    String tenantId,
    String id,
    String reversalEntryId,
  ) {
    return (update(expenses)
          ..where(
            ($ExpensesTable t) => t.tenantId.equals(tenantId) & t.id.equals(id),
          ))
        .write(
      ExpensesCompanion(
        isVoided: const Value<bool>(true),
        reversalEntryId: Value<String>(reversalEntryId),
        updatedAt: Value<DateTime>(DateTime.now().toUtc()),
      ),
    );
  }

  Future<void> insertSalaryRecord(SalaryRecordsCompanion row) =>
      into(salaryRecords).insert(row);

  Future<SalaryRecordRow?> getSalaryRecord(String tenantId, String id) {
    return (select(salaryRecords)
          ..where(
            ($SalaryRecordsTable t) =>
                t.tenantId.equals(tenantId) & t.id.equals(id),
          ))
        .getSingleOrNull();
  }

  Future<void> markSalaryRecordVoided(String tenantId, String id) {
    return (update(salaryRecords)
          ..where(
            ($SalaryRecordsTable t) =>
                t.tenantId.equals(tenantId) & t.id.equals(id),
          ))
        .write(
      SalaryRecordsCompanion(
        isVoided: const Value<bool>(true),
        updatedAt: Value<DateTime>(DateTime.now().toUtc()),
      ),
    );
  }

  Future<void> insertAuditLog(AuditLogsCompanion row) =>
      into(auditLogs).insert(row);

  Future<List<AuditLogRow>> listAuditLogs(String tenantId, {int limit = 50}) {
    return (select(auditLogs)
          ..where(($AuditLogsTable t) => t.tenantId.equals(tenantId))
          ..orderBy(<OrderClauseGenerator<$AuditLogsTable>>[
            ($AuditLogsTable t) => OrderingTerm.desc(t.createdAt),
            ($AuditLogsTable t) => OrderingTerm.desc(t.id),
          ])
          ..limit(limit))
        .get();
  }
}
