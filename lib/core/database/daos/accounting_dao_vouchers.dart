import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/daos/accounting_dao.dart';
import 'package:drift/drift.dart';

/// Voucher (expenses, salary records) and immutable audit-log operations for
/// [AccountingDao], keeping `accounting_dao.dart` focused on ledger queries.
extension AccountingDaoVouchers on AccountingDao {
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
