import 'dart:io';
import 'dart:typed_data';

import 'package:classico_pro/core/backup/backup_cloud_storage.dart';
import 'package:classico_pro/core/backup/backup_engine.dart';
import 'package:classico_pro/core/backup/backup_models.dart';
import 'package:classico_pro/core/config/app_config.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/operations/auth_controller.dart';
import 'package:classico_pro/core/security/device_session_auth_service.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/security/license_service.dart';
import 'package:classico_pro/core/security/license_state_storage.dart';
import 'package:classico_pro/core/security/secure_kv_store.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/ui_services/app_restart_service.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class BackupsListState {
  const BackupsListState({
    this.isLoading = false,
    this.isBusy = false,
    this.localItems = const <({File file, BackupManifest manifest})>[],
    this.cloudItems = const <CloudBackupObject>[],
    this.cloudAvailable = false,
    this.cloudMessage,
  });

  final bool isLoading;
  final bool isBusy;
  final List<({File file, BackupManifest manifest})> localItems;
  final List<CloudBackupObject> cloudItems;
  final bool cloudAvailable;
  final String? cloudMessage;

  BackupsListState copyWith({
    bool? isLoading,
    bool? isBusy,
    List<({File file, BackupManifest manifest})>? localItems,
    List<CloudBackupObject>? cloudItems,
    bool? cloudAvailable,
    String? cloudMessage,
    bool clearCloudMessage = false,
  }) => BackupsListState(
    isLoading: isLoading ?? this.isLoading,
    isBusy: isBusy ?? this.isBusy,
    localItems: localItems ?? this.localItems,
    cloudItems: cloudItems ?? this.cloudItems,
    cloudAvailable: cloudAvailable ?? this.cloudAvailable,
    cloudMessage: clearCloudMessage ? null : (cloudMessage ?? this.cloudMessage),
  );
}

/// Loads and manages BOTH local `.cbk.gz` backups and private Supabase
/// Storage `tenant-backups` objects (CountMarble-style dual listing).
class BackupsListController extends Notifier<BackupsListState> {
  @override
  BackupsListState build() => const BackupsListState();

  Future<BackupEngine> _engine() async {
    final Directory support = await getApplicationSupportDirectory();
    return BackupEngine(
      db: ref.read(appDatabaseProvider),
      backupRootDir: Directory(p.join(support.path, 'backups')),
    );
  }

  Future<DeviceSessionToken?> _cachedToken({bool forceRefresh = false}) async {
    if (!AppConfig.isCloudConfigured) return null;
    final DeviceSessionAuthService auth = ref.read(deviceSessionAuthProvider);
    final DeviceSessionToken? cached = await auth.readCachedSession();
    if (!forceRefresh && cached != null && cached.accessToken.isNotEmpty && !cached.needsRefresh) {
      return cached;
    }
    try {
      final LicenseState license = ref.read(licenseProvider);
      if (license.isLinkedSubordinate && license.deviceSerial.isNotEmpty) {
        return await auth.exchangeLinked(deviceSerial: license.deviceSerial);
      }
      final String? savedKey = await LicenseStateStorage(
        ref.read(secureKvStoreProvider),
      ).readLicenseKey();
      if (savedKey != null && savedKey.isNotEmpty && license.deviceSerial.isNotEmpty) {
        return await auth.exchangeMaster(
          deviceSerial: license.deviceSerial,
          licenseKey: savedKey,
        );
      }
    } on Object {
      // Return cached token if offline or refresh fails transiently.
    }
    return cached;
  }

  Future<void> refresh() async {
    state = state.copyWith(isLoading: true, clearCloudMessage: true);
    List<({File file, BackupManifest manifest})> locals =
        const <({File file, BackupManifest manifest})>[];
    List<CloudBackupObject> clouds = const <CloudBackupObject>[];
    bool cloudOk = false;
    String? cloudMsg;

    try {
      final BackupEngine engine = await _engine();
      final List<File> files = await engine.listLocalBackupFiles();
      final List<({File file, BackupManifest manifest})> loaded =
          <({File file, BackupManifest manifest})>[];
      for (final File f in files) {
        try {
          loaded.add((file: f, manifest: await engine.verifyBackupFile(f)));
        } on Object {
          continue;
        }
      }
      loaded.sort(
        (a, b) => b.manifest.createdAtUtc.compareTo(a.manifest.createdAtUtc),
      );
      locals = loaded;
    } on Object {
      locals = const <({File file, BackupManifest manifest})>[];
    }

    try {
      final DeviceSessionToken? tok = await _cachedToken();
      if (tok == null || tok.accessToken.isEmpty || tok.tenantId.isEmpty) {
        cloudMsg = AppConfig.isCloudConfigured
            ? 'سجّل تفعيل الجهاز للوصول إلى النسخ السحابية.'
            : 'السحابة غير مهيأة حالياً.';
      } else {
        cloudOk = true;
        final SupabaseHttpBackupStorage storage = SupabaseHttpBackupStorage();
        try {
          Future<List<CloudBackupObject>> fetchAll(DeviceSessionToken t) async {
            final List<CloudBackupObject> all = <CloudBackupObject>[];
            for (final BackupTier tier in const <BackupTier>[
              BackupTier.hourly,
              BackupTier.daily,
              BackupTier.weekly,
              BackupTier.monthly,
            ]) {
              all.addAll(
                await storage.listBackups(
                  accessToken: t.accessToken,
                  tenantId: t.tenantId,
                  tier: tier,
                ),
              );
            }
            all.sort((a, b) => b.createdAtUtc.compareTo(a.createdAtUtc));
            return all;
          }

          try {
            clouds = await fetchAll(tok);
          } on BackupException catch (e) {
            if (!e.message.contains('400') && !e.message.contains('401')) rethrow;
            final DeviceSessionToken? refreshed = await _cachedToken(forceRefresh: true);
            if (refreshed == null || refreshed.accessToken.isEmpty) rethrow;
            clouds = await fetchAll(refreshed);
          }
        } finally {
          storage.dispose();
        }
      }
    } on Object catch (e) {
      cloudMsg = 'تعذر تحميل النسخ السحابية: $e';
    }

    if (!ref.mounted) return;
    state = state.copyWith(
      isLoading: false,
      localItems: locals,
      cloudItems: clouds,
      cloudAvailable: cloudOk,
      cloudMessage: cloudMsg,
    );
  }

  Future<void> uploadCloudBackupNow() async {
    final StaffSession? session = ref.read(activeStaffSessionProvider);
    final DeviceSessionToken? tok = await _cachedToken();
    if (session == null || tok == null || tok.accessToken.isEmpty) {
      ref.read(toastProvider.notifier).warning('لا توجد جلسة سحابية نشطة حالياً.');
      return;
    }
    state = state.copyWith(isBusy: true);
    final SupabaseHttpBackupStorage storage = SupabaseHttpBackupStorage();
    try {
      final BackupEngine engine = await _engine();
      final BackupResult res = await engine.createLocalBackup(
        tier: BackupTier.daily,
        reason: 'manual_cloud_backup',
        tenantId: session.tenantId,
        skipIfUnchanged: false,
      );
      if (res.filePath == null || res.manifest == null) {
        throw const BackupException('EMPTY_BACKUP', 'لم يتم إنشاء ملف النسخة.');
      }
      final Uint8List bytes = await File(res.filePath!).readAsBytes();
      final String name = p.basename(res.filePath!);
      try {
        await storage.uploadBackup(
          accessToken: tok.accessToken,
          objectKey: 'tenants/${tok.tenantId}/${BackupTier.daily.folderName}/$name',
          bytes: bytes,
        );
      } on BackupException catch (e) {
        if (!e.message.contains('400') && !e.message.contains('401')) rethrow;
        final DeviceSessionToken? refreshed = await _cachedToken(forceRefresh: true);
        if (refreshed == null || refreshed.accessToken.isEmpty) rethrow;
        await storage.uploadBackup(
          accessToken: refreshed.accessToken,
          objectKey: 'tenants/${refreshed.tenantId}/${BackupTier.daily.folderName}/$name',
          bytes: bytes,
        );
      }
      if (ref.mounted) {
        ref.read(toastProvider.notifier).success(
          'تم رفع النسخة الاحتياطية للسحابة بنجاح (${(bytes.length / 1024).toStringAsFixed(1)} KB).',
          title: 'النسخ السحابي',
        );
      }
      await refresh();
    } on Object catch (e) {
      if (ref.mounted) {
        ref.read(toastProvider.notifier).error('فشل الرفع للسحابة: $e', title: 'النسخ السحابي');
      }
    } finally {
      storage.dispose();
      if (ref.mounted) state = state.copyWith(isBusy: false);
    }
  }

  Future<void> restoreCloudBackup(CloudBackupObject entry) async {
    final DeviceSessionToken? tok = await _cachedToken();
    if (tok == null || tok.accessToken.isEmpty) return;
    state = state.copyWith(isBusy: true);
    final SupabaseHttpBackupStorage storage = SupabaseHttpBackupStorage();
    File? tmp;
    try {
      final Uint8List bytes = await storage.downloadBackup(
        accessToken: tok.accessToken,
        objectKey: entry.objectKey,
      );
      final Directory dir = await getTemporaryDirectory();
      tmp = File(p.join(dir.path, 'restore_${DateTime.now().millisecondsSinceEpoch}.cbk.gz'));
      await tmp.writeAsBytes(bytes, flush: true);
      final BackupEngine engine = await _engine();
      final RestoreResult res = await engine.restoreFromFile(tmp);
      if (ref.mounted) {
        ref.read(toastProvider.notifier).success(
          'تمت استعادة النسخة السحابية (${res.restoredRecords} سجل). سيتم إعادة تشغيل البرنامج تلقائياً...',
          title: 'استعادة سحابية',
        );
      }
      await refresh();
      AppRestartService.scheduleRestart(
        onSoftReset: () async {
          ref.read(authProvider.notifier).logout();
          await ref.read(authProvider.notifier).hydrate();
        },
      );
    } on Object catch (e) {
      if (ref.mounted) {
        ref.read(toastProvider.notifier).error('فشلت الاستعادة السحابية: $e', title: 'استعادة سحابية');
      }
    } finally {
      storage.dispose();
      if (tmp != null && tmp.existsSync()) {
        try {
          await tmp.delete();
        } on Object {
          // Ignore temp cleanup failure.
        }
      }
      if (ref.mounted) state = state.copyWith(isBusy: false);
    }
  }

  Future<void> restoreLocalBackup(File file) async {
    state = state.copyWith(isBusy: true);
    try {
      final BackupEngine engine = await _engine();
      final RestoreResult res = await engine.restoreFromFile(file);
      if (ref.mounted) {
        ref.read(toastProvider.notifier).success(
          'تمت الاستعادة المحلية بنجاح (${res.restoredRecords} سجل). سيتم إعادة تشغيل البرنامج تلقائياً...',
          title: 'استعادة محلية',
        );
      }
      await refresh();
      AppRestartService.scheduleRestart(
        onSoftReset: () async {
          ref.read(authProvider.notifier).logout();
          await ref.read(authProvider.notifier).hydrate();
        },
      );
    } on Object catch (e) {
      if (ref.mounted) {
        ref.read(toastProvider.notifier).error('فشلت الاستعادة المحلية: $e', title: 'استعادة محلية');
      }
    } finally {
      if (ref.mounted) state = state.copyWith(isBusy: false);
    }
  }
}

final NotifierProvider<BackupsListController, BackupsListState>
backupsListProvider =
    NotifierProvider<BackupsListController, BackupsListState>(
      BackupsListController.new,
    );
