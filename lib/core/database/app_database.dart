import 'package:classico_pro/core/database/daos/accounting_dao.dart';
import 'package:classico_pro/core/database/daos/inventory_dao.dart';
import 'package:classico_pro/core/database/daos/operations_dao.dart';
import 'package:classico_pro/core/database/tables/accounting_and_hr_tables.dart';
import 'package:classico_pro/core/database/tables/inventory_and_lounge_tables.dart';
import 'package:classico_pro/core/database/tables/local_sync_tables.dart';
import 'package:classico_pro/core/database/tables/tenant_and_device_tables.dart';
import 'package:classico_pro/core/database/tables/tournaments_and_licensing_tables.dart';
import 'package:drift/drift.dart';

part 'app_database.g.dart';

/// Classico Pro v4 Local SQLite Database (Drift).
///
/// Mirrors the 32 cloud tables in `supabase/migrations/20261227000001..000002`
/// 1:1 (zero `cp_` prefixes), plus 3 local-only sync/cache tables:
/// `sync_outbox`, `sync_cursors`, and `cache_meta`.
@DriftDatabase(
  tables: <Type>[
    // Core tenant, staff, devices & sessions (8)
    Tenants,
    Branches,
    TenantDevices,
    Users,
    DevicePricingTypes,
    GamingDevices,
    Sessions,
    SessionOrders,
    // Inventory, BOM, lounge POS & customers (9)
    RawIngredients,
    MenuItems,
    Recipes,
    RecipeItems,
    StockMovements,
    Customers,
    LoungeInvoices,
    LoungeInvoiceItems,
    CustomerLedger,
    // Double-entry accounting, summaries, expenses & HR (6)
    LedgerAccounts,
    JournalEntries,
    JournalLines,
    DailyFinancialSummaries,
    Expenses,
    SalaryRecords,
    // Tournaments, licensing, idempotency & audit logs (9)
    Tournaments,
    TournamentPlayers,
    TournamentMatches,
    TournamentPayments,
    LicenseControls,
    LinkedDeviceGrants,
    DeviceLinkRequests,
    ProcessedMutations,
    AuditLogs,
    // Local-only sync & cache tables (3)
    SyncOutbox,
    SyncCursors,
    CacheMeta,
  ],
  daos: <Type>[
    AccountingDao,
    InventoryDao,
    OperationsDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  /// Immutable append-only tables protected by SQLite BEFORE UPDATE/DELETE
  /// triggers mirroring `supabase/migrations/20261227000003_auth_helpers_and_guards.sql`.
  static const List<String> immutableTables = <String>[
    'audit_logs',
    'journal_entries',
    'journal_lines',
    'stock_movements',
    'customer_ledger',
    'tournament_payments',
    'processed_mutations',
  ];

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
      await installImmutabilityTriggers();
    },
    beforeOpen: (OpeningDetails details) async {
      await customStatement('PRAGMA foreign_keys = ON;');
      await customStatement('PRAGMA busy_timeout = 5000;');
      // Always ensure triggers exist (idempotent across upgrades/reopens).
      await installImmutabilityTriggers();
    },
  );

  /// Installs append-only immutability triggers idempotently.
  Future<void> installImmutabilityTriggers() async {
    for (final String table in immutableTables) {
      await customStatement('''
        CREATE TRIGGER IF NOT EXISTS trg_${table}_no_update
        BEFORE UPDATE ON $table
        BEGIN
          SELECT RAISE(ABORT, 'IMMUTABLE_RECORD: Table $table is append-only; use a reversal entry instead.');
        END;
      ''');
      await customStatement('''
        CREATE TRIGGER IF NOT EXISTS trg_${table}_no_delete
        BEFORE DELETE ON $table
        BEGIN
          SELECT RAISE(ABORT, 'IMMUTABLE_RECORD: Table $table is append-only; use a reversal entry instead.');
        END;
      ''');
    }
  }

  /// Drops append-only triggers temporarily for atomic restore / tenant wipe.
  Future<void> dropImmutabilityTriggers() async {
    for (final String table in immutableTables) {
      await customStatement('DROP TRIGGER IF EXISTS trg_${table}_no_update;');
      await customStatement('DROP TRIGGER IF EXISTS trg_${table}_no_delete;');
    }
  }

  /// Drops immutability triggers, disables FK checks **outside** the SQLite
  /// transaction (PRAGMA foreign_keys is a silent no-op inside BEGIN!), clears
  /// every table child-before-parent, re-installs triggers, restores FK checks,
  /// and runs `VACUUM` so prior tenant rows do not linger on disk.
  Future<void> wipeAllTenantData() async {
    await customStatement('PRAGMA foreign_keys = OFF;');
    try {
      await transaction(() async {
        await dropImmutabilityTriggers();
        for (final TableInfo<Table, Object?> table in allTables.toList().reversed) {
          await customStatement('DELETE FROM ${table.actualTableName};');
        }
        await installImmutabilityTriggers();
      });
      await customStatement('VACUUM;');
    } finally {
      await customStatement('PRAGMA foreign_keys = ON;');
    }
  }
}
