// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'accounting_dao.dart';

// ignore_for_file: type=lint
mixin _$AccountingDaoMixin on DatabaseAccessor<AppDatabase> {
  $TenantsTable get tenants => attachedDatabase.tenants;
  $LedgerAccountsTable get ledgerAccounts => attachedDatabase.ledgerAccounts;
  $BranchesTable get branches => attachedDatabase.branches;
  $UsersTable get users => attachedDatabase.users;
  $JournalEntriesTable get journalEntries => attachedDatabase.journalEntries;
  $JournalLinesTable get journalLines => attachedDatabase.journalLines;
  $DailyFinancialSummariesTable get dailyFinancialSummaries =>
      attachedDatabase.dailyFinancialSummaries;
  $CustomersTable get customers => attachedDatabase.customers;
  $CustomerLedgerTable get customerLedger => attachedDatabase.customerLedger;
  $RawIngredientsTable get rawIngredients => attachedDatabase.rawIngredients;
  $ExpensesTable get expenses => attachedDatabase.expenses;
  $SalaryRecordsTable get salaryRecords => attachedDatabase.salaryRecords;
  $TenantDevicesTable get tenantDevices => attachedDatabase.tenantDevices;
  $AuditLogsTable get auditLogs => attachedDatabase.auditLogs;
  AccountingDaoManager get managers => AccountingDaoManager(this);
}

class AccountingDaoManager {
  final _$AccountingDaoMixin _db;
  AccountingDaoManager(this._db);
  $$TenantsTableTableManager get tenants =>
      $$TenantsTableTableManager(_db.attachedDatabase, _db.tenants);
  $$LedgerAccountsTableTableManager get ledgerAccounts =>
      $$LedgerAccountsTableTableManager(
        _db.attachedDatabase,
        _db.ledgerAccounts,
      );
  $$BranchesTableTableManager get branches =>
      $$BranchesTableTableManager(_db.attachedDatabase, _db.branches);
  $$UsersTableTableManager get users =>
      $$UsersTableTableManager(_db.attachedDatabase, _db.users);
  $$JournalEntriesTableTableManager get journalEntries =>
      $$JournalEntriesTableTableManager(
        _db.attachedDatabase,
        _db.journalEntries,
      );
  $$JournalLinesTableTableManager get journalLines =>
      $$JournalLinesTableTableManager(_db.attachedDatabase, _db.journalLines);
  $$DailyFinancialSummariesTableTableManager get dailyFinancialSummaries =>
      $$DailyFinancialSummariesTableTableManager(
        _db.attachedDatabase,
        _db.dailyFinancialSummaries,
      );
  $$CustomersTableTableManager get customers =>
      $$CustomersTableTableManager(_db.attachedDatabase, _db.customers);
  $$CustomerLedgerTableTableManager get customerLedger =>
      $$CustomerLedgerTableTableManager(
        _db.attachedDatabase,
        _db.customerLedger,
      );
  $$RawIngredientsTableTableManager get rawIngredients =>
      $$RawIngredientsTableTableManager(
        _db.attachedDatabase,
        _db.rawIngredients,
      );
  $$ExpensesTableTableManager get expenses =>
      $$ExpensesTableTableManager(_db.attachedDatabase, _db.expenses);
  $$SalaryRecordsTableTableManager get salaryRecords =>
      $$SalaryRecordsTableTableManager(_db.attachedDatabase, _db.salaryRecords);
  $$TenantDevicesTableTableManager get tenantDevices =>
      $$TenantDevicesTableTableManager(_db.attachedDatabase, _db.tenantDevices);
  $$AuditLogsTableTableManager get auditLogs =>
      $$AuditLogsTableTableManager(_db.attachedDatabase, _db.auditLogs);
}
