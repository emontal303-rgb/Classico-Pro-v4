import 'dart:io';

import 'package:classico_pro/core/backup/backup_cloud_storage.dart';
import 'package:classico_pro/core/backup/backup_codec.dart';
import 'package:classico_pro/core/backup/backup_db_io.dart';
import 'package:classico_pro/core/backup/backup_models.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

/// Compressed `.cbk.gz` GFS Backup & Recovery Engine.
///
/// Features:
/// - Exports/restores all 32 cloud-mirrored tables (exact FK-safe ordering +
///   immutability trigger drop/reinstall during restore).
/// - Mandatory pre-risky snapshot (`createPreRiskySnapshot`).
/// - Hash-gated local GFS rotation (`24` hourly / `30` daily / `12` monthly).
/// - Cloud private storage upload (`7` daily / `4` weekly / `3` monthly) with
///   empty-DB guard (`operationalRecordCount > 0`) & hash-gating.
/// - Integrity check (`verifyBackupFile`) + rollback snapshot before restore +
///   automatic recovery from latest valid backup (`recoverLatestValidBackup`).
class BackupEngine {
  BackupEngine({
    required this.db,
    required this.backupRootDir,
    this.cloudStorage,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const int localHourlyKeep = 6;
  static const int localDailyKeep = 30;
  static const int localMonthlyKeep = 12;

  static const int cloudHourlyKeep = 6;
  static const int cloudDailyKeep = 7;
  static const int cloudWeeklyKeep = 4;
  static const int cloudMonthlyKeep = 3;

  static const String _metaLastLocalHashPrefix = 'backup_last_hash_';
  static const String _metaLastCloudHashPrefix = 'cloud_backup_last_hash_';

  final AppDatabase db;
  final Directory backupRootDir;
  final CloudBackupStorage? cloudStorage;
  final DateTime Function() _clock;

  /// Creates a local `.cbk.gz` archive (skips unchanged content when
  /// [skipIfUnchanged] is true for periodic hourly/daily/monthly runs).
  Future<BackupResult> createLocalBackup({
    required BackupTier tier,
    String reason = 'scheduled',
    String? tenantId,
    String? passphrase,
    bool skipIfUnchanged = true,
  }) async {
    final ({
      Map<String, List<Map<String, Object?>>> tables,
      int operationalCount,
    }) dump = await BackupDbIo.exportTables(db);

    final ({Uint8List bytes, BackupManifest manifest}) encoded =
        await BackupCodec.encodeArchive(
          tables: dump.tables,
          schemaVersion: db.schemaVersion,
          tier: tier,
          reason: reason,
          operationalRecordCount: dump.operationalCount,
          tenantId: tenantId,
          passphrase: passphrase,
          createdAtUtc: _clock().toUtc(),
        );

    final String hashKey = '$_metaLastLocalHashPrefix${tier.name}';
    if (skipIfUnchanged && tier != BackupTier.snapshot) {
      final String? lastHash = await _readMeta(hashKey);
      if (lastHash == encoded.manifest.contentHashSha256) {
        return BackupResult(
          skippedUnchanged: true,
          manifest: encoded.manifest,
          uncompressedBytes: encoded.manifest.uncompressedBytes,
        );
      }
    }

    final Directory tierDir = Directory(p.join(backupRootDir.path, tier.folderName));
    if (!tierDir.existsSync()) {
      await tierDir.create(recursive: true);
    }

    final String stamp = encoded.manifest.createdAtUtc
        .toIso8601String()
        .replaceAll(':', '-')
        .replaceAll('.', '_');
    final File outFile = File(p.join(tierDir.path, 'classico_${tier.name}_$stamp.cbk.gz'));
    await outFile.writeAsBytes(encoded.bytes, flush: true);
    await _writeMeta(hashKey, encoded.manifest.contentHashSha256);

    final int pruned = await _pruneLocalTier(tier);
    return BackupResult(
      skippedUnchanged: false,
      filePath: outFile.path,
      manifest: encoded.manifest,
      compressedBytes: encoded.bytes.length,
      uncompressedBytes: encoded.manifest.uncompressedBytes,
      prunedCount: pruned,
    );
  }

  /// Mandatory safety snapshot taken before risky actions (restore, migration,
  /// bulk import, factory reset, or app update). Never hash-skipped.
  Future<BackupResult> createPreRiskySnapshot({
    required String reason,
    String? tenantId,
    String? passphrase,
  }) {
    return createLocalBackup(
      tier: BackupTier.snapshot,
      reason: reason,
      tenantId: tenantId,
      passphrase: passphrase,
      skipIfUnchanged: false,
    );
  }

  /// Uploads a compressed `.cbk.gz` backup to private Storage ONLY when:
  /// - `operationalRecordCount > 0` (empty-DB guard prevents wiping cloud history!)
  /// - `content_hash` differs from last uploaded hash for [tier].
  Future<BackupResult> uploadCloudBackup({
    required String tenantId,
    required String accessToken,
    required BackupTier tier,
    String reason = 'daily_cloud_backup',
    String? passphrase,
  }) async {
    final CloudBackupStorage? storage = cloudStorage;
    if (storage == null) {
      throw const BackupException('NO_CLOUD_STORAGE', 'التخزين السحابي غير متصل.');
    }
    final ({
      Map<String, List<Map<String, Object?>>> tables,
      int operationalCount,
    }) dump = await BackupDbIo.exportTables(db);

    if (dump.operationalCount <= 0) {
      return const BackupResult(skippedUnchanged: true);
    }

    final ({Uint8List bytes, BackupManifest manifest}) encoded =
        await BackupCodec.encodeArchive(
          tables: dump.tables,
          schemaVersion: db.schemaVersion,
          tier: tier,
          reason: reason,
          operationalRecordCount: dump.operationalCount,
          tenantId: tenantId,
          passphrase: passphrase,
          createdAtUtc: _clock().toUtc(),
        );

    final String hashKey = '$_metaLastCloudHashPrefix${tier.name}';
    final String? lastCloudHash = await _readMeta(hashKey);
    if (lastCloudHash == encoded.manifest.contentHashSha256) {
      return BackupResult(
        skippedUnchanged: true,
        manifest: encoded.manifest,
        uncompressedBytes: encoded.manifest.uncompressedBytes,
      );
    }

    final String stamp = encoded.manifest.createdAtUtc
        .toIso8601String()
        .replaceAll(':', '-')
        .replaceAll('.', '_');
    final String objectKey =
        'tenants/$tenantId/${tier.folderName}/classico_${tier.name}_$stamp.cbk.gz';
    await storage.uploadBackup(
      accessToken: accessToken,
      objectKey: objectKey,
      bytes: encoded.bytes,
    );
    await _writeMeta(hashKey, encoded.manifest.contentHashSha256);

    final int pruned = await _pruneCloudTier(storage, accessToken, tenantId, tier);
    return BackupResult(
      skippedUnchanged: false,
      filePath: objectKey,
      manifest: encoded.manifest,
      compressedBytes: encoded.bytes.length,
      uncompressedBytes: encoded.manifest.uncompressedBytes,
      prunedCount: pruned,
    );
  }

  /// Verifies file magic, header JSON, and `SHA-256` payload checksum.
  Future<BackupManifest> verifyBackupFile(File file) async {
    if (!file.existsSync()) {
      throw const BackupException('FILE_NOT_FOUND', 'ملف النسخة غير موجود.');
    }
    final Uint8List bytes = await file.readAsBytes();
    return BackupCodec.parseHeaderAndVerifyHash(bytes).manifest;
  }

  /// Safely restores a `.cbk.gz` archive:
  /// 1. Validates SHA-256, optional AES-256-GCM MAC, gzip, & content hash FIRST.
  /// 2. Creates an automatic local rollback snapshot of current DB state.
  /// 3. Replaces tables atomically with FK-safe ordering & reinstalled triggers.
  Future<RestoreResult> restoreFromFile(
    File file, {
    String? passphrase,
    bool createRollbackSnapshot = true,
  }) async {
    if (!file.existsSync()) {
      throw const BackupException('FILE_NOT_FOUND', 'ملف النسخة غير موجود.');
    }
    final Uint8List bytes = await file.readAsBytes();
    final ({
      BackupManifest manifest,
      Map<String, List<Map<String, Object?>>> tables,
    }) decoded = await BackupCodec.decodeArchive(bytes, passphrase: passphrase);

    String? rollbackPath;
    if (createRollbackSnapshot) {
      final BackupResult snap = await createPreRiskySnapshot(
        reason: 'pre_restore_rollback',
        tenantId: decoded.manifest.tenantId,
        passphrase: passphrase,
      );
      rollbackPath = snap.filePath;
    }

    final int count = await BackupDbIo.restoreTables(db, decoded.tables);
    return RestoreResult(
      restoredRecords: count,
      manifest: decoded.manifest,
      rollbackSnapshotPath: rollbackPath,
    );
  }

  /// Scans local backup tiers newest-first, skips corrupt files, and restores
  /// the latest integrity-verified backup automatically. Prefers non-empty
  /// backups (`operationalRecordCount > 0`) so an empty rollback snapshot
  /// never masks valid business history.
  Future<RestoreResult> recoverLatestValidBackup({String? passphrase}) async {
    final List<File> candidates = await listLocalBackupFiles();
    File? emptyFallback;
    for (final File file in candidates) {
      try {
        final BackupManifest manifest = await verifyBackupFile(file);
        if (manifest.operationalRecordCount <= 0) {
          emptyFallback ??= file;
          continue;
        }
        return await restoreFromFile(
          file,
          passphrase: passphrase,
          createRollbackSnapshot: false,
        );
      } on BackupException {
        continue;
      } on Object {
        continue;
      }
    }
    if (emptyFallback != null) {
      return restoreFromFile(
        emptyFallback,
        passphrase: passphrase,
        createRollbackSnapshot: false,
      );
    }
    throw const BackupException(
      'NO_VALID_BACKUP',
      'لم يتم العثور على نسخة احتياطية سليمة للاسترداد التلقائي.',
    );
  }

  Future<List<File>> listLocalBackupFiles({BackupTier? tier}) async {
    if (!backupRootDir.existsSync()) return const <File>[];
    final List<File> files = <File>[];
    final List<BackupTier> tiers = tier == null ? BackupTier.values : <BackupTier>[tier];
    for (final BackupTier t in tiers) {
      final Directory dir = Directory(p.join(backupRootDir.path, t.folderName));
      if (!dir.existsSync()) continue;
      for (final FileSystemEntity e in dir.listSync()) {
        if (e is File && e.path.endsWith('.cbk.gz')) {
          files.add(e);
        }
      }
    }
    files.sort((File a, File b) {
      final int cmp = b.lastModifiedSync().compareTo(a.lastModifiedSync());
      if (cmp != 0) return cmp;
      return p.basename(b.path).compareTo(p.basename(a.path));
    });
    return files;
  }

  Future<int> _pruneLocalTier(BackupTier tier) async {
    final int? keep = switch (tier) {
      BackupTier.hourly => localHourlyKeep,
      BackupTier.daily => localDailyKeep,
      BackupTier.monthly => localMonthlyKeep,
      BackupTier.snapshot => 10,
      BackupTier.weekly => null,
    };
    if (keep == null) return 0;
    final List<File> files = await listLocalBackupFiles(tier: tier);
    if (files.length <= keep) return 0;
    int removed = 0;
    for (int i = keep; i < files.length; i++) {
      await files[i].delete();
      removed++;
    }
    return removed;
  }

  Future<int> _pruneCloudTier(
    CloudBackupStorage storage,
    String accessToken,
    String tenantId,
    BackupTier tier,
  ) async {
    final int keep = switch (tier) {
      BackupTier.daily => cloudDailyKeep,
      BackupTier.weekly => cloudWeeklyKeep,
      BackupTier.monthly => cloudMonthlyKeep,
      BackupTier.hourly => cloudHourlyKeep,
      BackupTier.snapshot => 3,
    };
    final List<CloudBackupObject> objects = await storage.listBackups(
      accessToken: accessToken,
      tenantId: tenantId,
      tier: tier,
    );
    if (objects.length <= keep) return 0;
    final List<CloudBackupObject> sorted = List<CloudBackupObject>.from(objects)
      ..sort(
        (CloudBackupObject a, CloudBackupObject b) =>
            b.createdAtUtc.compareTo(a.createdAtUtc),
      );
    final List<String> toDelete = sorted
        .skip(keep)
        .map((CloudBackupObject o) => o.objectKey)
        .toList(growable: false);
    await storage.removeBackups(
      accessToken: accessToken,
      objectKeys: toDelete,
    );
    return toDelete.length;
  }

  Future<String?> _readMeta(String key) async {
    final CacheMetaRow? row = await (db.select(db.cacheMeta)
          ..where(($CacheMetaTable t) => t.key.equals(key)))
        .getSingleOrNull();
    return row?.value;
  }

  Future<void> _writeMeta(String key, String value) {
    return db.into(db.cacheMeta).insertOnConflictUpdate(
      CacheMetaCompanion.insert(
        key: key,
        value: value,
        contentHash: Value<String?>(value),
        updatedAt: Value<DateTime>(_clock().toUtc()),
      ),
    );
  }
}
