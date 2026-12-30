/// Policy configuration for [SmartCacheCleaner].
class CacheCleanerConfig {
  const CacheCleanerConfig({
    this.maxImageCacheBytes = defaultMaxImageCacheBytes,
    this.tempFileMaxAge = const Duration(hours: 24),
    this.syncedOutboxRetention = const Duration(days: 7),
    this.vacuumFreelistThreshold = 0.20,
  });

  static const int defaultMaxImageCacheBytes = 50 * 1024 * 1024; // 50 MB

  final int maxImageCacheBytes;
  final Duration tempFileMaxAge;
  final Duration syncedOutboxRetention;
  final double vacuumFreelistThreshold;
}

/// Read-only preview shown in Settings before running cache cleanup.
class CacheCleanupPreview {
  const CacheCleanupPreview({
    required this.imageCacheBytesToFree,
    required this.imageCacheFilesToDelete,
    required this.tempBytesToFree,
    required this.tempFilesToDelete,
    required this.expiredLogBytesToFree,
    required this.expiredLogFilesToDelete,
    required this.syncedOutboxRowsToPurge,
    required this.dbFreelistRatio,
    required this.willVacuumDb,
  });

  final int imageCacheBytesToFree;
  final int imageCacheFilesToDelete;
  final int tempBytesToFree;
  final int tempFilesToDelete;
  final int expiredLogBytesToFree;
  final int expiredLogFilesToDelete;
  final int syncedOutboxRowsToPurge;
  final double dbFreelistRatio;
  final bool willVacuumDb;

  int get totalBytesToFree =>
      imageCacheBytesToFree + tempBytesToFree + expiredLogBytesToFree;

  double get totalMegabytesToFree => totalBytesToFree / (1024 * 1024);
}

/// Result returned after [SmartCacheCleaner.clean] executes.
class CacheCleanupReport {
  const CacheCleanupReport({
    required this.bytesFreed,
    required this.imageFilesDeleted,
    required this.tempFilesDeleted,
    required this.logFilesDeleted,
    required this.syncedOutboxRowsPurged,
    required this.ranVacuum,
    required this.ranWalCheckpoint,
  });

  final int bytesFreed;
  final int imageFilesDeleted;
  final int tempFilesDeleted;
  final int logFilesDeleted;
  final int syncedOutboxRowsPurged;
  final bool ranVacuum;
  final bool ranWalCheckpoint;

  double get megabytesFreed => bytesFreed / (1024 * 1024);
}
