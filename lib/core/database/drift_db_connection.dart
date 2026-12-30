import 'dart:io';

import 'package:classico_pro/core/database/app_database.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

/// Opens the persistent WAL-mode Drift SQLite database on Windows & Android.
QueryExecutor openPersistentDriftConnection({String fileName = 'classico_pro.sqlite'}) {
  return LazyDatabase(() async {
    final Directory supportDir = await getApplicationSupportDirectory();
    await supportDir.create(recursive: true);
    final File dbFile = File(p.join(supportDir.path, fileName));
    return NativeDatabase.createInBackground(
      dbFile,
      setup: (sqlite.Database rawDb) {
        // Configure WAL + foreign keys + NORMAL sync before first query.
        rawDb.execute('PRAGMA journal_mode = WAL;');
        rawDb.execute('PRAGMA synchronous = NORMAL;');
        rawDb.execute('PRAGMA foreign_keys = ON;');
        rawDb.execute('PRAGMA busy_timeout = 5000;');
      },
    );
  });
}

/// Opens an isolated in-memory database for deterministic unit tests.
AppDatabase openInMemoryTestDatabase() {
  return AppDatabase(
    DatabaseConnection(
      NativeDatabase.memory(
        setup: (sqlite.Database rawDb) {
          rawDb.execute('PRAGMA foreign_keys = ON;');
        },
      ),
      closeStreamsSynchronously: true,
    ),
  );
}
