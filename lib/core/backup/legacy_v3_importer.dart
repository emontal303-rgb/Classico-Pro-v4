import 'dart:convert';
import 'dart:io';

import 'package:classico_pro/core/backup/backup_db_io.dart';
import 'package:classico_pro/core/backup/backup_engine.dart';
import 'package:classico_pro/core/backup/legacy_v3_transform.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/security/auth_lock_controller.dart';
import 'package:path/path.dart' as p;

/// Safely imports a legacy Classico V3 `database.json` file from local device
/// storage into Drift SQLite:
/// 1. Validates JSON structure & transforms in memory (PBKDF2, zero Base64,
///    deduplicated payments/debts/expenses, balanced `SUM == 0` journals).
/// 2. Verifies exact `0.00 EGP` reconciliation before touching SQLite.
/// 3. Takes a mandatory `.cbk.gz` pre-import safety snapshot via [BackupEngine].
/// 4. Restores atomically inside one SQLite transaction via [BackupDbIo].
class LegacyV3Importer {
  const LegacyV3Importer({
    required this.db,
    required this.backupEngine,
    required this.brandingRootDir,
  });

  final AppDatabase db;
  final BackupEngine backupEngine;
  final Directory brandingRootDir;

  Future<LegacyV3ImportReport> importFromFile({
    required File file,
    required String targetSerial,
    String? currentTenantId,
    int pbkdf2Iterations = SecretHasher.defaultIterations,
  }) async {
    if (!file.existsSync()) {
      throw const FileSystemException('ملف النسخة الاحتياطية غير موجود.');
    }
    String raw = await file.readAsString(encoding: utf8);
    if (raw.isNotEmpty && raw.codeUnitAt(0) == 0xfeff) {
      raw = raw.substring(1);
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException catch (e) {
      throw FormatException('ملف JSON تالف أو غير صالح: ${e.message}');
    }
    if (decoded is! Map<String, Object?> ||
        !LegacyV3Transform.looksLikeLegacyV3Json(decoded)) {
      throw const FormatException(
        'هذا الملف ليس نسخة Classico V3 صالحة (لم يُعثر على جداول classico_*).',
      );
    }

    final ({
      Map<String, List<Map<String, Object?>>> tables,
      LegacyV3ImportReport report,
    }) result = await LegacyV3Transform.transform(
      legacy: decoded,
      targetSerial: targetSerial,
      brandingOutDir: Directory(p.join(brandingRootDir.path, 'branding')),
      pbkdf2Iterations: pbkdf2Iterations,
    );

    if (!result.report.ok || result.report.discrepancyPiasters != 0) {
      throw StateError(
        'فشلت المطابقة المالية قبل الاستيراد (فرق: ${result.report.discrepancyPiasters} قرش). لم يتم تعديل قاعدة البيانات.',
      );
    }

    await backupEngine.createPreRiskySnapshot(
      reason: 'pre_legacy_v3_import',
      tenantId: currentTenantId,
    );

    await BackupDbIo.restoreTables(db, result.tables);
    return result.report;
  }
}
