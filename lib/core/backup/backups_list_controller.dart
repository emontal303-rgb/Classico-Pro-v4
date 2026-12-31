import 'dart:io';
import 'dart:typed_data';

import 'package:classico_pro/core/backup/backup_cloud_storage.dart';
import 'package:classico_pro/core/backup/backup_engine.dart';
import 'package:classico_pro/core/backup/backup_models.dart';
import 'package:classico_pro/core/config/app_config.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/security/device_session_auth_service.dart';
import 'package:classico_pro/core/security/staff_session.dart';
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

  Future<DeviceSessionToken?> _cachedToken() async {
    if (!AppConfig.isCloudConfigured) return null;
    return ref.read(deviceSessionAuthProvider).readCachedSession();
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
          final List<CloudBackupObject> all = <CloudBackupObject>[];
          for (final BackupTier tier in const <BackupTier>[
            BackupTier.daily,
            BackupTier.weekly,
            BackupTier.monthly,
          ]) {
            all.addAll(
              await storage.listBackups(
                accessToken: tok.accessToken,
                tenantId: tok.tenantId,
                tier: tier,
              ),
            );
          }
          all.sort((a, b) => b.createdAtUtc.compareTo(a.createdAtUtc));
          clouds = all;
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
      await storage.uploadBackup(
        accessToken: tok.accessToken,
        objectKey: 'tenants/${tok.tenantId}/${BackupTier.daily.folderName}/$name',
        bytes: bytes,
      );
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
          'تمت استعادة النسخة السحابية (${res.restoredRecords} سجل).',
          title: 'استعادة سحابية',
        );
      }
      await refresh();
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
          'تمت الاستعادة المحلية بنجاح (${res.restoredRecords} سجل).',
          title: 'استعادة محلية',
        );
      }
      await refresh();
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
