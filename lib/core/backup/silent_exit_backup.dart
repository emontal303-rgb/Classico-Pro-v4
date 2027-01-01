import 'dart:io';

import 'package:classico_pro/core/backup/backup_engine.dart';
import 'package:classico_pro/core/backup/backup_models.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Runs a silent, non-blocking compressed local backup right after the Desktop
/// window is hidden on exit so the user sees instant shutdown with zero lag.
Future<void> runSilentBackupOnExit({
  required AppDatabase db,
  required String? tenantId,
  Duration timeout = const Duration(seconds: 4),
}) async {
  if (tenantId == null || tenantId.isEmpty) return;
  try {
    final Directory support = await getApplicationSupportDirectory();
    final BackupEngine engine = BackupEngine(
      db: db,
      backupRootDir: Directory(p.join(support.path, 'backups')),
    );
    await engine
        .createLocalBackup(
          tier: BackupTier.hourly,
          reason: 'silent_on_close',
          tenantId: tenantId,
          skipIfUnchanged: true,
        )
        .timeout(timeout);
  } on Object {
    // Never delay or crash app exit if silent backup fails or times out.
  }
}