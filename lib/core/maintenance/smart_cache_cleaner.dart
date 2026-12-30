import 'dart:io';

import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/diagnostics/rotating_logger.dart';
import 'package:classico_pro/core/maintenance/cache_cleaner_models.dart';
import 'package:classico_pro/core/sync/sync_outbox_store.dart';
import 'package:drift/drift.dart';

/// Safe, non-destructive local cache & SQLite maintenance engine.
///
/// Strictly preserves:
/// - All business tables, customers, invoices, ledgers, and stock.
/// - All `pending`, `in_flight`, `retry_wait`, and `needs_review` outbox rows.
/// - Auth tokens, licenses, and Dark/Light theme preferences.
class SmartCacheCleaner {
  SmartCacheCleaner({
    required this.db,
    required this.outbox,
    this.imageCacheDir,
    this.tempExportsDir,
    this.logger,
    this.config = const CacheCleanerConfig(),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AppDatabase db;
  final SyncOutboxStore outbox;
  final Directory? imageCacheDir;
  final Directory? tempExportsDir;
  final RotatingLogger? logger;
  final CacheCleanerConfig config;
  final DateTime Function() _clock;

  /// Computes how many bytes & rows can be safely reclaimed without mutating
  /// anything on disk.
  Future<CacheCleanupPreview> preview() async {
    final DateTime now = _clock().toUtc();
    final List<File> imageVictims = _selectLruImageVictims();
    final List<File> tempVictims = _selectExpiredTempFiles(now);
    final List<File> logVictims = await _selectExpiredLogFiles(now);
    final int syncedOutboxCount = await outbox.countSyncedOlderThan(
      config.syncedOutboxRetention,
    );
    final double freelistRatio = await _readDbFreelistRatio();

    return CacheCleanupPreview(
      imageCacheBytesToFree: _sumFileBytes(imageVictims),
      imageCacheFilesToDelete: imageVictims.length,
      tempBytesToFree: _sumFileBytes(tempVictims),
      tempFilesToDelete: tempVictims.length,
      expiredLogBytesToFree: _sumFileBytes(logVictims),
      expiredLogFilesToDelete: logVictims.length,
      syncedOutboxRowsToPurge: syncedOutboxCount,
      dbFreelistRatio: freelistRatio,
      willVacuumDb: freelistRatio > config.vacuumFreelistThreshold,
    );
  }

  /// Executes all safe cleanup steps and returns exact bytes reclaimed.
  Future<CacheCleanupReport> clean() async {
    final DateTime now = _clock().toUtc();
    int bytesFreed = 0;

    // 1. LRU image cache eviction (`<= 50 MB` cap).
    final List<File> imageVictims = _selectLruImageVictims();
    int imgDeleted = 0;
    for (final File file in imageVictims) {
      bytesFreed += _safeDelete(file);
      imgDeleted++;
    }

    // 2. Temporary PDF/PNG/Excel exports older than 24h.
    final List<File> tempVictims = _selectExpiredTempFiles(now);
    int tempDeleted = 0;
    for (final File file in tempVictims) {
      bytesFreed += _safeDelete(file);
      tempDeleted++;
    }

    // 3. Expired rotating log files (> 14 days).
    final List<File> logVictims = await _selectExpiredLogFiles(now);
    int logsDeleted = 0;
    for (final File file in logVictims) {
      bytesFreed += _safeDelete(file);
      logsDeleted++;
    }
    if (logger != null) {
      await logger!.pruneExpired();
    }

    // 4. Purge ONLY `synced` outbox rows older than 7 days.
    final int outboxPurged = await outbox.purgeOldSynced(
      retention: config.syncedOutboxRetention,
    );

    // 5. SQLite maintenance: WAL truncate + optimize + conditional VACUUM (> 20%).
    bool ranCheckpoint = false;
    bool ranVacuum = false;
    try {
      await db.customStatement('PRAGMA wal_checkpoint(TRUNCATE);');
      ranCheckpoint = true;
    } on Object {
      // In-memory SQLite reports no WAL file; safe to continue.
    }
    await db.customStatement('PRAGMA optimize;');

    final double freelistRatio = await _readDbFreelistRatio();
    if (freelistRatio > config.vacuumFreelistThreshold) {
      await db.customStatement('VACUUM;');
      ranVacuum = true;
    }

    return CacheCleanupReport(
      bytesFreed: bytesFreed,
      imageFilesDeleted: imgDeleted,
      tempFilesDeleted: tempDeleted,
      logFilesDeleted: logsDeleted,
      syncedOutboxRowsPurged: outboxPurged,
      ranVacuum: ranVacuum,
      ranWalCheckpoint: ranCheckpoint,
    );
  }

  /// Selects oldest-accessed image cache files until total size <= cap.
  List<File> _selectLruImageVictims() {
    final Directory? dir = imageCacheDir;
    if (dir == null || !dir.existsSync()) return const <File>[];
    final List<({File file, DateTime accessed, int size})> files =
        dir
            .listSync(recursive: true)
            .whereType<File>()
            .map((File f) {
              final FileStat stat = f.statSync();
              return (file: f, accessed: stat.accessed.toUtc(), size: stat.size);
            })
            .toList()
          ..sort(
            (a, b) => a.accessed.compareTo(b.accessed),
          );

    int total = files.fold<int>(0, (int sum, item) => sum + item.size);
    if (total <= config.maxImageCacheBytes) return const <File>[];

    final List<File> victims = <File>[];
    for (final entry in files) {
      if (total <= config.maxImageCacheBytes) break;
      victims.add(entry.file);
      total -= entry.size;
    }
    return victims;
  }

  List<File> _selectExpiredTempFiles(DateTime nowUtc) {
    final Directory? dir = tempExportsDir;
    if (dir == null || !dir.existsSync()) return const <File>[];
    final DateTime cutoff = nowUtc.subtract(config.tempFileMaxAge);
    return dir
        .listSync(recursive: true)
        .whereType<File>()
        .where((File f) => f.statSync().modified.toUtc().isBefore(cutoff))
        .toList(growable: false);
  }

  Future<List<File>> _selectExpiredLogFiles(DateTime nowUtc) async {
    final RotatingLogger? log = logger;
    if (log == null) return const <File>[];
    final Directory dir = await log.resolveLogDirectory();
    if (!dir.existsSync()) return const <File>[];
    final DateTime cutoff = nowUtc.subtract(log.retention);
    return dir
        .listSync()
        .whereType<File>()
        .where((File f) => f.statSync().modified.toUtc().isBefore(cutoff))
        .toList(growable: false);
  }

  Future<double> _readDbFreelistRatio() async {
    final QueryRow pageCountRow = await db
        .customSelect('PRAGMA page_count;')
        .getSingle();
    final QueryRow freeCountRow = await db
        .customSelect('PRAGMA freelist_count;')
        .getSingle();
    final int pages = (pageCountRow.data.values.first as num?)?.toInt() ?? 0;
    final int freePages = (freeCountRow.data.values.first as num?)?.toInt() ?? 0;
    if (pages <= 0) return 0;
    return freePages / pages;
  }

  int _sumFileBytes(List<File> files) =>
      files.fold<int>(0, (int sum, File f) => sum + f.statSync().size);

  int _safeDelete(File file) {
    try {
      final int size = file.existsSync() ? file.lengthSync() : 0;
      if (file.existsSync()) {
        file.deleteSync();
      }
      return size;
    } on FileSystemException {
      return 0;
    }
  }
}
