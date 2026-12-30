import 'dart:async';

import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/drift_db_connection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Singleton Drift database provider shared across Desktop and Mobile shells.
final Provider<AppDatabase> appDatabaseProvider = Provider<AppDatabase>(
  (Ref ref) {
    final AppDatabase db = AppDatabase(openPersistentDriftConnection());
    ref.onDispose(() {
      unawaited(db.close());
    });
    return db;
  },
);
