import 'package:classico_pro/core/database/app_database.dart';
import 'package:drift/drift.dart';

/// SQLite dump & atomic FK-safe restore helper extracted from `BackupEngine`.
abstract final class BackupDbIo {
  /// Operational tables counted for the cloud empty-DB upload guard.
  static const Set<String> operationalTables = <String>{
    'gaming_devices',
    'sessions',
    'lounge_invoices',
    'customers',
    'menu_items',
    'raw_ingredients',
    'expenses',
    'salary_records',
    'tournaments',
    'journal_entries',
  };

  /// Local-only tables excluded from tenant backup dumps.
  static const Set<String> excludedLocalTables = <String>{
    'sync_outbox',
    'sync_cursors',
    'cache_meta',
  };

  static Future<({
    Map<String, List<Map<String, Object?>>> tables,
    int operationalCount,
  })> exportTables(AppDatabase db) async {
    final Map<String, List<Map<String, Object?>>> result =
        <String, List<Map<String, Object?>>>{};
    int operational = 0;

    for (final TableInfo<Table, Object?> table in db.allTables) {
      final String name = table.actualTableName;
      if (excludedLocalTables.contains(name)) continue;
      final List<QueryRow> rows = await db
          .customSelect('SELECT * FROM "$name";')
          .get();
      result[name] = rows
          .map((QueryRow r) => Map<String, Object?>.from(r.data))
          .toList(growable: false);
      if (operationalTables.contains(name)) {
        operational += rows.length;
      }
    }
    return (tables: result, operationalCount: operational);
  }

  static Future<int> restoreTables(
    AppDatabase db,
    Map<String, List<Map<String, Object?>>> tables,
  ) async {
    int totalRows = 0;
    await db.customStatement('PRAGMA foreign_keys = OFF;');
    try {
      await db.transaction(() async {
        await db.dropImmutabilityTriggers();

        for (final TableInfo<Table, Object?> table
            in db.allTables.toList().reversed) {
          final String name = table.actualTableName;
          if (excludedLocalTables.contains(name)) continue;
          await db.customStatement('DELETE FROM "$name";');
        }

        for (final TableInfo<Table, Object?> table in db.allTables) {
          final String name = table.actualTableName;
          if (excludedLocalTables.contains(name)) continue;
          final List<Map<String, Object?>> rows =
              tables[name] ?? const <Map<String, Object?>>[];
          for (final Map<String, Object?> row in rows) {
            if (row.isEmpty) continue;
            final List<String> cols = row.keys.toList(growable: false);
            final String colSql = cols.map((String c) => '"$c"').join(', ');
            final String q = List<String>.filled(cols.length, '?').join(', ');
            final List<Object?> args =
                cols.map((String c) => row[c]).toList(growable: false);
            await db.customStatement(
              'INSERT INTO "$name" ($colSql) VALUES ($q);',
              args,
            );
            totalRows++;
          }
        }

        await db.installImmutabilityTriggers();
      });
    } finally {
      await db.customStatement('PRAGMA foreign_keys = ON;');
    }
    return totalRows;
  }
}
