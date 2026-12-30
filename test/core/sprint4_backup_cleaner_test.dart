import 'dart:io';

import 'package:classico_pro/core/backup/backup_cloud_storage.dart';
import 'package:classico_pro/core/backup/backup_codec.dart';
import 'package:classico_pro/core/backup/backup_engine.dart';
import 'package:classico_pro/core/backup/backup_models.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/diagnostics/rotating_logger.dart';
import 'package:classico_pro/core/maintenance/cache_cleaner_models.dart';
import 'package:classico_pro/core/maintenance/smart_cache_cleaner.dart';
import 'package:classico_pro/core/sync/sync_models.dart';
import 'package:classico_pro/core/sync/sync_outbox_store.dart';
import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

class _FakeCloudBackupStorage implements CloudBackupStorage {
  final Map<String, ({Uint8List bytes, DateTime createdAt})> objects =
      <String, ({Uint8List bytes, DateTime createdAt})>{};

  DateTime clockNow = DateTime.utc(2026, 12, 28, 12);

  @override
  Future<void> uploadBackup({
    required String accessToken,
    required String objectKey,
    required Uint8List bytes,
  }) async {
    if (!objectKey.startsWith('tenants/')) {
      throw const BackupException('BAD_PATH', 'Missing tenant prefix');
    }
    objects[objectKey] = (bytes: bytes, createdAt: clockNow);
  }

  @override
  Future<Uint8List> downloadBackup({
    required String accessToken,
    required String objectKey,
  }) async => objects[objectKey]!.bytes;

  @override
  Future<List<CloudBackupObject>> listBackups({
    required String accessToken,
    required String tenantId,
    required BackupTier tier,
  }) async {
    final String prefix = 'tenants/$tenantId/${tier.folderName}/';
    return objects.entries
        .where((MapEntry<String, ({Uint8List bytes, DateTime createdAt})> e) =>
            e.key.startsWith(prefix))
        .map(
          (MapEntry<String, ({Uint8List bytes, DateTime createdAt})> e) =>
              CloudBackupObject(
                objectKey: e.key,
                tier: tier,
                createdAtUtc: e.value.createdAt,
                sizeBytes: e.value.bytes.length,
              ),
        )
        .toList(growable: false);
  }

  @override
  Future<void> removeBackups({
    required String accessToken,
    required List<String> objectKeys,
  }) async {
    for (final String k in objectKeys) {
      objects.remove(k);
    }
  }
}

void main() {
  test('BackupEngine: .cbk.gz compression, AES-256-GCM, tamper check, restore & GFS rotation', () async {
    final Directory tmp = await Directory.systemTemp.createTemp('cp_bkp_test_');
    addTearDown(() => tmp.delete(recursive: true));

    DateTime now = DateTime.utc(2026, 12, 28, 10);
    const String tenantId = '11111111-1111-4111-8111-111111111111';
    final AppDatabase db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final _FakeCloudBackupStorage cloud = _FakeCloudBackupStorage();
    final BackupEngine engine = BackupEngine(
      db: db,
      backupRootDir: Directory(p.join(tmp.path, 'backups')),
      cloudStorage: cloud,
      clock: () => now,
    );

    // 1. Empty-DB guard blocks uploading empty cloud backup!
    final BackupResult emptyCloud = await engine.uploadCloudBackup(
      tenantId: tenantId,
      accessToken: 'jwt',
      tier: BackupTier.daily,
    );
    expect(emptyCloud.skippedUnchanged, isTrue);
    expect(cloud.objects, isEmpty);

    // Seed tenant + operational records (Arabic + repeated text for compression).
    await db.into(db.tenants).insert(
      TenantsCompanion.insert(
        id: tenantId,
        businessName: const Value<String>('كافيه كلاسيكو برو'),
        masterDeviceSerial: 'CP-WIN-BKP0-0000-0001',
      ),
    );
    for (int i = 0; i < 40; i++) {
      await db.into(db.customers).insert(
        CustomersCompanion.insert(
          id: 'cust-$i',
          tenantId: tenantId,
          name: 'عميل مميز رقم $i',
          balancePiasters: Value<int>(i * 1500),
          notes: const Value<String>('ملاحظة متكررة لاختبار ضغط Gzip العالي في النسخ الاحتياطي.'),
        ),
      );
    }
    await db.into(db.auditLogs).insert(
      AuditLogsCompanion.insert(
        id: 'aud-1',
        tenantId: tenantId,
        action: 'backup_seed',
        entityType: 'system',
      ),
    );

    // 2. Compressed local backup + hash-gating skips identical run.
    final BackupResult first = await engine.createLocalBackup(
      tier: BackupTier.hourly,
      tenantId: tenantId,
    );
    expect(first.skippedUnchanged, isFalse);
    expect(first.compressedBytes, lessThan(first.uncompressedBytes));
    expect(first.compressionSavingsRatio, greaterThan(0.5));

    final BackupResult second = await engine.createLocalBackup(
      tier: BackupTier.hourly,
      tenantId: tenantId,
    );
    expect(second.skippedUnchanged, isTrue);

    // 3. AES-256-GCM encryption + wrong password + single-byte tamper check.
    final ({Uint8List bytes, BackupManifest manifest}) encrypted =
        await BackupCodec.encodeArchive(
          tables: <String, List<Map<String, Object?>>>{
            'customers': <Map<String, Object?>>[
              <String, Object?>{'id': 'c1', 'name': 'أحمد'},
            ],
          },
          schemaVersion: 1,
          tier: BackupTier.snapshot,
          reason: 'enc_test',
          operationalRecordCount: 1,
          passphrase: 'StrongPass#2026',
          kdfIterations: 2000,
        );
    expect(encrypted.manifest.encrypted, isTrue);

    await expectLater(
      BackupCodec.decodeArchive(encrypted.bytes, passphrase: 'WrongPass'),
      throwsA(
        isA<BackupException>().having(
          (BackupException e) => e.code,
          'code',
          'DECRYPT_FAILED',
        ),
      ),
    );

    final Uint8List tampered = Uint8List.fromList(encrypted.bytes);
    tampered[tampered.length - 1] ^= 0x01;
    await expectLater(
      BackupCodec.decodeArchive(tampered, passphrase: 'StrongPass#2026'),
      throwsA(
        isA<BackupException>().having(
          (BackupException e) => e.code,
          'code',
          'CHECKSUM_MISMATCH',
        ),
      ),
    );

    final decodedEnc = await BackupCodec.decodeArchive(
      encrypted.bytes,
      passphrase: 'StrongPass#2026',
    );
    expect(decodedEnc.tables['customers']!.single['name'], 'أحمد');

    // 4. Restore creates rollback snapshot, recovers data & reinstalls triggers.
    await db.wipeAllTenantData();
    expect((await db.select(db.customers).get()), isEmpty);

    final RestoreResult restored = await engine.restoreFromFile(
      File(first.filePath!),
    );
    expect(restored.rollbackSnapshotPath, isNotNull);
    expect((await db.select(db.customers).get()).length, 40);
    await expectLater(
      db.customStatement(
        "UPDATE audit_logs SET action = 'evil' WHERE id = 'aud-1';",
      ),
      throwsA(isA<Exception>()),
    );

    // 5. Auto-recovery skips corrupt newest backup file.
    final File corruptNewest = File(
      p.join(tmp.path, 'backups', 'snapshot', 'classico_snapshot_9999.cbk.gz'),
    );
    await corruptNewest.writeAsBytes(Uint8List.fromList(<int>[1, 2, 3, 4]));
    corruptNewest.setLastModifiedSync(DateTime.utc(2027, 1, 1));
    await db.wipeAllTenantData();
    final RestoreResult recovered = await engine.recoverLatestValidBackup();
    expect(recovered.restoredRecords, greaterThan(40));

    // 6. Cloud pruning keeps max 7 daily archives under `tenants/<id>/daily/`.
    for (int day = 1; day <= 9; day++) {
      now = DateTime.utc(2026, 12, day, 20);
      cloud.clockNow = now;
      await db.into(db.customers).insert(
        CustomersCompanion.insert(
          id: 'cloud-c-$day',
          tenantId: tenantId,
          name: 'تحديث يوم $day',
        ),
      );
      await engine.uploadCloudBackup(
        tenantId: tenantId,
        accessToken: 'jwt',
        tier: BackupTier.daily,
      );
    }
    final List<CloudBackupObject> dailyCloud = await cloud.listBackups(
      accessToken: 'jwt',
      tenantId: tenantId,
      tier: BackupTier.daily,
    );
    expect(dailyCloud.length, BackupEngine.cloudDailyKeep);
  });

  test('SmartCacheCleaner frees LRU images, old temps, logs & synced-only outbox safely', () async {
    final Directory tmp = await Directory.systemTemp.createTemp('cp_cache_test_');
    addTearDown(() => tmp.delete(recursive: true));

    final DateTime now = DateTime.utc(2026, 12, 28, 12);
    final AppDatabase db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final SyncOutboxStore outbox = SyncOutboxStore(db, clock: () => now);

    // Seed tenant + customer (must NEVER be touched!).
    await db.into(db.tenants).insert(
      TenantsCompanion.insert(
        id: 't-1',
        masterDeviceSerial: 'CP-WIN-CLN0-0000-0001',
      ),
    );
    await db.into(db.customers).insert(
      CustomersCompanion.insert(
        id: 'c-keep',
        tenantId: 't-1',
        name: 'عميل مهم جداً',
      ),
    );

    // Image cache: 3 files of 600 bytes with cap = 1000 bytes -> evict 2 oldest!
    final Directory imgDir = await Directory(p.join(tmp.path, 'imgs')).create();
    final File imgOld1 = File(p.join(imgDir.path, 'a.webp'))
      ..writeAsBytesSync(List<int>.filled(600, 1))
      ..setLastAccessedSync(now.subtract(const Duration(days: 5)));
    final File imgOld2 = File(p.join(imgDir.path, 'b.webp'))
      ..writeAsBytesSync(List<int>.filled(600, 2))
      ..setLastAccessedSync(now.subtract(const Duration(days: 2)));
    final File imgNew = File(p.join(imgDir.path, 'c.webp'))
      ..writeAsBytesSync(List<int>.filled(600, 3))
      ..setLastAccessedSync(now.subtract(const Duration(hours: 1)));

    // Temp exports: 1 old (>24h), 1 fresh (<24h).
    final Directory tempDir = await Directory(p.join(tmp.path, 'tmp')).create();
    final File tempOld = File(p.join(tempDir.path, 'old.pdf'))
      ..writeAsBytesSync(List<int>.filled(500, 9))
      ..setLastModifiedSync(now.subtract(const Duration(hours: 30)));
    final File tempFresh = File(p.join(tempDir.path, 'fresh.pdf'))
      ..writeAsBytesSync(List<int>.filled(500, 9))
      ..setLastModifiedSync(now.subtract(const Duration(hours: 2)));

    // Expired log (> 14d).
    final RotatingLogger logger = RotatingLogger(
      logDirectory: tmp,
      clock: () => now,
    );
    final Directory logDir = await logger.resolveLogDirectory();
    final File expiredLog = File(p.join(logDir.path, 'classico_pro_1.log'))
      ..writeAsStringSync('old log line\n')
      ..setLastModifiedSync(now.subtract(const Duration(days: 20)));

    // Outbox: old synced (purge), fresh synced (keep), pending & needs_review (KEEP!).
    await db.into(db.syncOutbox).insert(
      SyncOutboxCompanion.insert(
        mutationId: 'm-old-synced',
        tenantId: 't-1',
        entityType: 'customers',
        entityId: 'c1',
        operation: 'upsert',
        payloadJson: '{}',
        status: const Value<String>('synced'),
        updatedAt: Value<DateTime>(now.subtract(const Duration(days: 10))),
      ),
    );
    await db.into(db.syncOutbox).insert(
      SyncOutboxCompanion.insert(
        mutationId: 'm-fresh-synced',
        tenantId: 't-1',
        entityType: 'customers',
        entityId: 'c2',
        operation: 'upsert',
        payloadJson: '{}',
        status: const Value<String>('synced'),
        updatedAt: Value<DateTime>(now.subtract(const Duration(days: 2))),
      ),
    );
    await outbox.enqueue(
      tenantId: 't-1',
      entityType: 'customers',
      entityId: 'c3',
      operation: SyncOperation.upsert,
      payload: <String, dynamic>{'id': 'c3'},
      mutationIdOverride: 'm-pending',
    );
    await db.into(db.syncOutbox).insert(
      SyncOutboxCompanion.insert(
        mutationId: 'm-dlq',
        tenantId: 't-1',
        entityType: 'customers',
        entityId: 'c4',
        operation: 'upsert',
        payloadJson: '{}',
        status: const Value<String>('needs_review'),
        updatedAt: Value<DateTime>(now.subtract(const Duration(days: 30))),
      ),
    );

    final SmartCacheCleaner cleaner = SmartCacheCleaner(
      db: db,
      outbox: outbox,
      imageCacheDir: imgDir,
      tempExportsDir: tempDir,
      logger: logger,
      config: const CacheCleanerConfig(maxImageCacheBytes: 1000),
      clock: () => now,
    );

    final CacheCleanupPreview preview = await cleaner.preview();
    expect(preview.imageCacheFilesToDelete, 2);
    expect(preview.tempFilesToDelete, 1);
    expect(preview.expiredLogFilesToDelete, 1);
    expect(preview.syncedOutboxRowsToPurge, 1);

    final CacheCleanupReport report = await cleaner.clean();
    expect(report.imageFilesDeleted, 2);
    expect(report.tempFilesDeleted, 1);
    expect(report.logFilesDeleted, 1);
    expect(report.syncedOutboxRowsPurged, 1);
    expect(report.bytesFreed, greaterThan(1700));

    expect(imgOld1.existsSync(), isFalse);
    expect(imgOld2.existsSync(), isFalse);
    expect(imgNew.existsSync(), isTrue);
    expect(tempOld.existsSync(), isFalse);
    expect(tempFresh.existsSync(), isTrue);
    expect(expiredLog.existsSync(), isFalse);

    final List<SyncOutboxRow> remainingOutbox = await db.select(db.syncOutbox).get();
    final Set<String> remainingIds =
        remainingOutbox.map((SyncOutboxRow r) => r.mutationId).toSet();
    expect(remainingIds, <String>{'m-fresh-synced', 'm-pending', 'm-dlq'});

    // Business data completely untouched!
    expect((await db.select(db.customers).get()).single.name, 'عميل مهم جداً');
  });
}
