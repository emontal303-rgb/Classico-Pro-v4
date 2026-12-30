import 'dart:io';

import 'package:classico_pro/core/accounting/accounting_exception.dart';
import 'package:classico_pro/core/accounting/ledger_account_codes.dart';
import 'package:classico_pro/core/accounting/posting_service.dart';
import 'package:classico_pro/core/accounting/reversal_service.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/drift_db_connection.dart';
import 'package:drift/drift.dart' as drift;
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late PostingService posting;
  late ReversalService reversal;

  const String tenantId = 'tenant-001';
  const String userId = 'user-admin';
  final DateTime fixedNow = DateTime.utc(2026, 12, 27, 14, 0, 0);

  setUp(() async {
    db = openInMemoryTestDatabase();
    posting = PostingService(db);
    reversal = ReversalService(db, posting);

    await db.into(db.tenants).insert(
      TenantsCompanion.insert(
        id: tenantId,
        masterDeviceSerial: 'CP-WIN-TEST-0001',
      ),
    );
    await db.into(db.users).insert(
      UsersCompanion.insert(
        id: userId,
        tenantId: tenantId,
        username: 'admin',
        passwordHash: 'pbkdf2:test',
      ),
    );
    await posting.ensureDefaultAccounts(tenantId);
  });

  tearDown(() async {
    await db.close();
  });

  test('Drift schema matches supabase migrations 000001..000002 1:1 (no cp_ prefix)', () async {
    final String sql1 = File(
      'supabase/migrations/20261227000001_core_schema.sql',
    ).readAsStringSync();
    final String sql2 = File(
      'supabase/migrations/20261227000002_accounting_hr_tournaments_licensing.sql',
    ).readAsStringSync();
    final Map<String, Set<String>> pgSchema = _parsePostgresCreateTables(
      '$sql1\n$sql2',
    );
    expect(pgSchema.length, 32);

    final List<drift.QueryRow> sqliteTables = await db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'",
        )
        .get();
    final Set<String> driftTableNames = sqliteTables
        .map((drift.QueryRow r) => r.read<String>('name'))
        .toSet();

    for (final String name in driftTableNames) {
      expect(name.startsWith('cp_'), isFalse, reason: 'No cp_ prefix allowed: $name');
    }
    for (final String localOnly in const <String>[
      'sync_outbox',
      'sync_cursors',
      'cache_meta',
    ]) {
      expect(driftTableNames.contains(localOnly), isTrue);
    }

    for (final MapEntry<String, Set<String>> entry in pgSchema.entries) {
      expect(
        driftTableNames.contains(entry.key),
        isTrue,
        reason: 'Missing Drift table for Postgres public.${entry.key}',
      );
      final List<drift.QueryRow> cols = await db
          .customSelect('PRAGMA table_info(${entry.key})')
          .get();
      final Set<String> sqliteCols = cols
          .map((drift.QueryRow r) => r.read<String>('name'))
          .toSet();
      expect(
        sqliteCols,
        equals(entry.value),
        reason: 'Column mismatch on table ${entry.key}',
      );
    }
  });

  test('SQLite triggers block UPDATE and DELETE on immutable tables', () async {
    final String entryId = await posting.postEntry(
      tenantId: tenantId,
      entryKind: 'opening_balance',
      processedByUserId: userId,
      postedAtUtc: fixedNow,
      lines: const <JournalLineDraft>[
        JournalLineDraft(
          accountCode: LedgerAccountCodes.cashDrawer,
          amountPiasters: 10000,
        ),
        JournalLineDraft(
          accountCode: LedgerAccountCodes.openingEquity,
          amountPiasters: -10000,
        ),
      ],
    );
    await posting.writeAuditLog(
      tenantId: tenantId,
      actorUserId: userId,
      action: 'test_immutable',
      entityType: 'journal_entry',
      entityId: entryId,
    );

    expect(
      () => db.customStatement("UPDATE journal_entries SET memo = 'tampered'"),
      throwsA(isA<Exception>()),
    );
    expect(
      () => db.customStatement('DELETE FROM journal_entries'),
      throwsA(isA<Exception>()),
    );
    expect(
      () => db.customStatement('UPDATE journal_lines SET amount_piasters = 1'),
      throwsA(isA<Exception>()),
    );
    expect(
      () => db.customStatement('DELETE FROM audit_logs'),
      throwsA(isA<Exception>()),
    );
  });

  test('PostingService enforces zero-sum invariant and updates daily rollup', () async {
    expect(
      () => posting.postEntry(
        tenantId: tenantId,
        entryKind: 'lounge_sale',
        processedByUserId: userId,
        lines: const <JournalLineDraft>[
          JournalLineDraft(
            accountCode: LedgerAccountCodes.cashDrawer,
            amountPiasters: 5000,
          ),
          JournalLineDraft(
            accountCode: LedgerAccountCodes.cafeRevenue,
            amountPiasters: -4999,
          ),
        ],
      ),
      throwsA(
        isA<AccountingException>().having(
          (AccountingException e) => e.code,
          'code',
          'UNBALANCED_JOURNAL_ENTRY',
        ),
      ),
    );

    final String entryId = await posting.postEntry(
      tenantId: tenantId,
      entryKind: 'lounge_sale',
      processedByUserId: userId,
      postedAtUtc: fixedNow,
      loungeCountDelta: 1,
      lines: const <JournalLineDraft>[
        JournalLineDraft(
          accountCode: LedgerAccountCodes.cashDrawer,
          amountPiasters: 5000,
        ),
        JournalLineDraft(
          accountCode: LedgerAccountCodes.cafeRevenue,
          amountPiasters: -5000,
        ),
        JournalLineDraft(
          accountCode: LedgerAccountCodes.cogs,
          amountPiasters: 840,
        ),
        JournalLineDraft(
          accountCode: LedgerAccountCodes.rawInventory,
          amountPiasters: -840,
        ),
      ],
    );

    final DailyFinancialSummaryRow? summary = await db.accountingDao
        .getDailySummary(
          tenantId: tenantId,
          branchId: null,
          summaryDate: '2026-12-27',
        );
    expect(summary, isNotNull);
    expect(summary!.loungeRevenuePiasters, 5000);
    expect(summary.cogsPiasters, 840);
    expect(summary.netProfitPiasters, 4160);
    expect(summary.loungeCount, 1);

    await reversal.reverseJournalEntry(
      tenantId: tenantId,
      originalEntryId: entryId,
      processedByUserId: userId,
      reason: 'خطأ كاشير',
      postedAtUtc: fixedNow,
    );
    expect(
      await db.accountingDao.sumAccountPiasters(
        tenantId: tenantId,
        accountCode: LedgerAccountCodes.cashDrawer,
      ),
      0,
    );
    final DailyFinancialSummaryRow? afterRev = await db.accountingDao
        .getDailySummary(
          tenantId: tenantId,
          branchId: null,
          summaryDate: '2026-12-27',
        );
    expect(afterRev!.netProfitPiasters, 0);
    expect(afterRev.loungeCount, 0);

    expect(
      () => reversal.reverseJournalEntry(
        tenantId: tenantId,
        originalEntryId: entryId,
        processedByUserId: userId,
        reason: 'duplicate',
      ),
      throwsA(
        isA<AccountingException>().having(
          (AccountingException e) => e.code,
          'code',
          'ALREADY_REVERSED',
        ),
      ),
    );
  });

  test('Drift stores timestamps strictly as ISO-8601 UTC text & wipeAllTenantData cleans safely', () async {
    await posting.postEntry(
      tenantId: tenantId,
      entryKind: 'opening_balance',
      processedByUserId: userId,
      postedAtUtc: fixedNow,
      lines: const <JournalLineDraft>[
        JournalLineDraft(
          accountCode: LedgerAccountCodes.cashDrawer,
          amountPiasters: 5000,
        ),
        JournalLineDraft(
          accountCode: LedgerAccountCodes.openingEquity,
          amountPiasters: -5000,
        ),
      ],
    );

    final drift.QueryRow raw = await db
        .customSelect('SELECT typeof(posted_at) AS t, posted_at FROM journal_entries LIMIT 1')
        .getSingle();
    expect(raw.read<String>('t'), 'text');
    expect(raw.read<String>('posted_at'), contains('2026-12-27T14:00:00'));
    expect(raw.read<String>('posted_at'), endsWith('Z'));

    // Wipe populated tenant DB (FK-safe outside tx) and verify immutability triggers survive.
    await db.wipeAllTenantData();
    final drift.QueryRow countRow = await db
        .customSelect('SELECT COUNT(*) AS c FROM journal_entries')
        .getSingle();
    expect(countRow.read<int>('c'), 0);

    await db.into(db.tenants).insert(
      TenantsCompanion.insert(id: 't-new', masterDeviceSerial: 'CP-WIN-NEW-0001'),
    );
    await db.into(db.users).insert(
      UsersCompanion.insert(
        id: 'u-new',
        tenantId: 't-new',
        username: 'owner',
        passwordHash: 'pbkdf2:new',
      ),
    );
    await posting.ensureDefaultAccounts('t-new');
    await posting.postEntry(
      tenantId: 't-new',
      entryKind: 'opening_balance',
      processedByUserId: 'u-new',
      postedAtUtc: fixedNow,
      lines: const <JournalLineDraft>[
        JournalLineDraft(
          accountCode: LedgerAccountCodes.cashDrawer,
          amountPiasters: 100,
        ),
        JournalLineDraft(
          accountCode: LedgerAccountCodes.openingEquity,
          amountPiasters: -100,
        ),
      ],
    );
    expect(
      () => db.customStatement('DELETE FROM journal_entries'),
      throwsA(isA<Exception>()),
    );
  });
}

Map<String, Set<String>> _parsePostgresCreateTables(String sql) {
  final Map<String, Set<String>> tables = <String, Set<String>>{};
  final RegExp tableRe = RegExp(
    r'CREATE TABLE public\.(\w+)\s*\((.*?)\);',
    dotAll: true,
  );
  const Set<String> constraintStarts = <String>{
    'UNIQUE',
    'PRIMARY',
    'FOREIGN',
    'CHECK',
    'CONSTRAINT',
  };
  for (final RegExpMatch match in tableRe.allMatches(sql)) {
    final String tableName = match.group(1)!;
    final String body = match.group(2)!;
    final Set<String> cols = <String>{};
    for (final String rawLine in body.split('\n')) {
      final String line = rawLine.trim();
      if (line.isEmpty || line.startsWith('--')) continue;
      final String firstToken = line.split(RegExp(r'\s+')).first;
      if (constraintStarts.contains(firstToken.toUpperCase())) continue;
      if (RegExp(r'^[a-z_][a-z0-9_]*$').hasMatch(firstToken)) {
        cols.add(firstToken);
      }
    }
    tables[tableName] = cols;
  }
  return tables;
}
