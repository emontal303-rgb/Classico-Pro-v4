import 'package:classico_pro/core/database/tables/inventory_and_lounge_tables.dart';
import 'package:classico_pro/core/database/tables/tenant_and_device_tables.dart';
import 'package:drift/drift.dart';

/// Chart of accounts matching `public.ledger_accounts`.
@DataClassName('LedgerAccountRow')
class LedgerAccounts extends Table {
  TextColumn get id => text()();
  TextColumn get tenantId => text().references(Tenants, #id, onDelete: KeyAction.cascade)();
  TextColumn get code => text()();
  TextColumn get name => text()();
  TextColumn get accountType => text().customConstraint(
    "NOT NULL CHECK (account_type IN ('asset', 'liability', 'equity', 'revenue', 'expense'))",
  )();
  BoolColumn get isSystem => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};

  @override
  List<Set<Column<Object>>> get uniqueKeys => <Set<Column<Object>>>[
    <Column<Object>>{tenantId, code},
  ];
}

/// Immutable double-entry journal header matching `public.journal_entries`.
@DataClassName('JournalEntryRow')
@TableIndex.sql('''
  CREATE INDEX idx_journal_entries_keyset
    ON journal_entries (tenant_id, posted_at DESC, id DESC);
''')
@TableIndex.sql('''
  CREATE UNIQUE INDEX uq_journal_reversal_once
    ON journal_entries (tenant_id, reversal_of_id)
    WHERE reversal_of_id IS NOT NULL;
''')
class JournalEntries extends Table {
  TextColumn get id => text()();
  TextColumn get tenantId => text().references(Tenants, #id, onDelete: KeyAction.cascade)();
  TextColumn get branchId => text().nullable().references(Branches, #id, onDelete: KeyAction.setNull)();
  TextColumn get entryKind => text().customConstraint(
    'NOT NULL CHECK (entry_kind IN ('
    "'session_sale', 'lounge_sale', 'credit_sale', 'customer_payment', "
    "'expense', 'ingredient_purchase', 'waste', 'stocktake_adjust', "
    "'salary_withdrawal', 'salary_settlement', 'tournament_fee', "
    "'tournament_prize', 'shift_variance', 'opening_balance', 'reversal'))",
  )();
  TextColumn get sourceEntityType => text().nullable()();
  TextColumn get sourceEntityId => text().nullable()();
  TextColumn get reversalOfId => text().nullable()();
  TextColumn get processedByUserId =>
      text().nullable().references(Users, #id, onDelete: KeyAction.restrict)();
  TextColumn get memo => text().withDefault(const Constant(''))();
  DateTimeColumn get postedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// Immutable double-entry journal line matching `public.journal_lines`.
/// Signed piasters: positive = Debit, negative = Credit. Sum per entry == 0.
@DataClassName('JournalLineRow')
@TableIndex(name: 'idx_journal_lines_entry', columns: {#journalEntryId})
class JournalLines extends Table {
  TextColumn get id => text()();
  TextColumn get tenantId => text().references(Tenants, #id, onDelete: KeyAction.cascade)();
  TextColumn get journalEntryId =>
      text().references(JournalEntries, #id, onDelete: KeyAction.restrict)();
  TextColumn get accountId =>
      text().references(LedgerAccounts, #id, onDelete: KeyAction.restrict)();
  IntColumn get amountPiasters => integer().customConstraint(
    'NOT NULL CHECK (amount_piasters <> 0)',
  )();
  TextColumn get lineMemo => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// Pre-aggregated daily financial rollup matching `public.daily_financial_summaries`.
@DataClassName('DailyFinancialSummaryRow')
@TableIndex.sql('''
  CREATE INDEX idx_daily_summaries_lookup
    ON daily_financial_summaries (tenant_id, summary_date DESC);
''')
@TableIndex.sql('''
  CREATE UNIQUE INDEX uq_daily_summaries_key
    ON daily_financial_summaries (tenant_id, COALESCE(branch_id, ''), summary_date);
''')
class DailyFinancialSummaries extends Table {
  TextColumn get id => text()();
  TextColumn get tenantId => text().references(Tenants, #id, onDelete: KeyAction.cascade)();
  TextColumn get branchId => text().nullable().references(Branches, #id, onDelete: KeyAction.setNull)();
  TextColumn get summaryDate => text()(); // ISO 'YYYY-MM-DD'
  IntColumn get psRevenuePiasters => integer().withDefault(const Constant(0))();
  IntColumn get loungeRevenuePiasters => integer().withDefault(const Constant(0))();
  IntColumn get tournamentRevenuePiasters => integer().withDefault(const Constant(0))();
  IntColumn get creditCollectedPiasters => integer().withDefault(const Constant(0))();
  IntColumn get cogsPiasters => integer().withDefault(const Constant(0))();
  IntColumn get expensesPiasters => integer().withDefault(const Constant(0))();
  IntColumn get salariesPiasters => integer().withDefault(const Constant(0))();
  IntColumn get wastePiasters => integer().withDefault(const Constant(0))();
  IntColumn get netProfitPiasters => integer().withDefault(const Constant(0))();
  IntColumn get sessionsCount => integer().withDefault(const Constant(0))();
  IntColumn get loungeCount => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// Operating expenses & goods purchases matching `public.expenses`.
@DataClassName('ExpenseRow')
@TableIndex(name: 'idx_expenses_tenant_updated', columns: {#tenantId, #updatedAt})
@TableIndex.sql('''
  CREATE INDEX idx_expenses_keyset
    ON expenses (tenant_id, occurred_at DESC, id DESC);
''')
class Expenses extends Table {
  TextColumn get id => text()();
  TextColumn get tenantId => text().references(Tenants, #id, onDelete: KeyAction.cascade)();
  TextColumn get branchId => text().nullable().references(Branches, #id, onDelete: KeyAction.setNull)();
  TextColumn get category => text().customConstraint(
    "NOT NULL CHECK (category IN ('goods', 'electricity', 'gas', 'water', 'rent', 'spare_parts', 'maintenance', 'petty', 'other'))",
  )();
  IntColumn get amountPiasters => integer().customConstraint(
    'NOT NULL CHECK (amount_piasters > 0)',
  )();
  TextColumn get rawIngredientId =>
      text().nullable().references(RawIngredients, #id, onDelete: KeyAction.setNull)();
  IntColumn get purchaseQtyBase => integer().nullable()(); // scaled x10,000
  TextColumn get processedByUserId => text().references(Users, #id, onDelete: KeyAction.restrict)();
  TextColumn get notes => text().withDefault(const Constant(''))();
  BoolColumn get isVoided => boolean().withDefault(const Constant(false))();
  TextColumn get reversalEntryId =>
      text().nullable().references(JournalEntries, #id, onDelete: KeyAction.setNull)();
  DateTimeColumn get occurredAt => dateTime().withDefault(currentDateAndTime)();
  TextColumn get legacyId => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// Staff salary withdrawals, settlements, and bonuses matching `public.salary_records`.
@DataClassName('SalaryRecordRow')
@TableIndex.sql('''
  CREATE INDEX idx_salary_records_emp
    ON salary_records (tenant_id, employee_user_id, occurred_at DESC);
''')
class SalaryRecords extends Table {
  TextColumn get id => text()();
  TextColumn get tenantId => text().references(Tenants, #id, onDelete: KeyAction.cascade)();
  TextColumn get branchId => text().nullable().references(Branches, #id, onDelete: KeyAction.setNull)();
  @ReferenceName('salaryRecordsAsEmployee')
  TextColumn get employeeUserId => text().references(Users, #id, onDelete: KeyAction.restrict)();
  @ReferenceName('salaryRecordsProcessed')
  TextColumn get processedByUserId => text().references(Users, #id, onDelete: KeyAction.restrict)();
  TextColumn get recordType => text().customConstraint(
    "NOT NULL CHECK (record_type IN ('withdrawal', 'settlement', 'bonus'))",
  )();
  IntColumn get amountPiasters => integer().customConstraint(
    'NOT NULL CHECK (amount_piasters > 0)',
  )();
  BoolColumn get isSettled => boolean().withDefault(const Constant(false))();
  BoolColumn get isVoided => boolean().withDefault(const Constant(false))();
  TextColumn get notes => text().withDefault(const Constant(''))();
  DateTimeColumn get occurredAt => dateTime().withDefault(currentDateAndTime)();
  TextColumn get legacyId => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}
