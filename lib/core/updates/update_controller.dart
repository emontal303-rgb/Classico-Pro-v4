import 'dart:async';
import 'dart:io';

import 'package:classico_pro/core/backup/backup_engine.dart';
import 'package:classico_pro/core/config/app_config.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/core/updates/update_models.dart';
import 'package:classico_pro/core/updates/update_service.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Resolves app version from `PackageInfo` with compile-time `AppConfig` fallback.
final FutureProvider<String> appVersionProvider = FutureProvider<String>(
  (Ref ref) async {
    try {
      final PackageInfo info = await PackageInfo.fromPlatform();
      final String v = info.version.trim();
      if (v.isNotEmpty) return v;
    } on Object {
      // Fallback for unit/widget tests or unsupported hosts.
    }
    return AppConfig.appVersion;
  },
);

final Provider<UpdateService> updateServiceProvider = Provider<UpdateService>(
  (Ref ref) {
    final UpdateService service = UpdateService(
      manifestUrl: AppConfig.updateManifestUrl,
      currentVersionProvider: () => ref.read(appVersionProvider.future),
      targetDirProvider: () async {
        final Directory temp = await getTemporaryDirectory();
        return Directory(p.join(temp.path, 'classico_updates'));
      },
      activeSessionsCounter: () async {
        final AppDatabase db = ref.read(appDatabaseProvider);
        final QueryRow sessionsRow = await db
            .customSelect(
              "SELECT COUNT(*) AS cnt FROM sessions WHERE status = 'running' AND deleted_at IS NULL;",
            )
            .getSingle();
        final QueryRow loungeRow = await db
            .customSelect(
              "SELECT COUNT(*) AS cnt FROM lounge_invoices WHERE status = 'open' AND deleted_at IS NULL;",
            )
            .getSingle();
        return sessionsRow.read<int>('cnt') + loungeRow.read<int>('cnt');
      },
      preUpdateSnapshot: (String reason) async {
        final AppDatabase db = ref.read(appDatabaseProvider);
        // Flush SQLite WAL frames into the main DB file so every running
        // session and open lounge invoice is 100% durable before restart.
        try {
          await db.customStatement('PRAGMA wal_checkpoint(FULL);');
        } on Object {
          // Best-effort checkpoint; snapshot export below still reads WAL.
        }
        final Directory support = await getApplicationSupportDirectory();
        final BackupEngine engine = BackupEngine(
          db: db,
          backupRootDir: Directory(p.join(support.path, 'backups')),
        );
        await engine.createPreRiskySnapshot(reason: reason);
      },
      androidAbisProvider: () async {
        if (!Platform.isAndroid) return const <String>[];
        try {
          final AndroidDeviceInfo info = await DeviceInfoPlugin().androidInfo;
          return info.supportedAbis;
        } on Object {
          return const <String>[];
        }
      },
    );
    ref.onDispose(service.dispose);
    return service;
  },
);

/// Riverpod v3 controller managing auto-update checks (`6h`), resumable
/// downloads, active-session deferral, and safe pre-update snapshots.
class UpdateController extends Notifier<UpdateState> {
  static const Duration autoCheckInterval = Duration(hours: 6);
  Timer? _periodicTimer;
  int _downloadRunId = 0;

  @override
  UpdateState build() {
    ref.onDispose(() {
      _periodicTimer?.cancel();
      _periodicTimer = null;
    });
    return const UpdateState(currentVersion: AppConfig.appVersion);
  }

  /// Starts periodic 6-hour checks (called strictly from real app boot, not tests).
  void startScheduledChecks() {
    if (_periodicTimer != null) return;
    if (AppConfig.updateManifestUrl.trim().isEmpty) return;
    unawaited(checkNow(silent: true));
    _periodicTimer = Timer.periodic(
      autoCheckInterval,
      (Timer _) => unawaited(checkNow(silent: true)),
    );
  }

  Future<void> checkNow({bool silent = false}) async {
    final UpdateService service = ref.read(updateServiceProvider);
    if (!silent) {
      state = state.copyWith(
        phase: UpdatePhase.checking,
        clearError: true,
        clearStatus: true,
      );
    }
    try {
      final UpdateState next = await service.checkForUpdate(previous: state);
      if (!ref.mounted) return;
      state = next;
      if (!silent) {
        if (next.phase == UpdatePhase.available && next.manifest != null) {
          ref.read(toastProvider.notifier).info(
            'يتوفر تحديث جديد (${next.manifest!.version}) جاهز للتنزيل.',
            title: 'تحديث جديد',
          );
        } else if (next.phase == UpdatePhase.upToDate) {
          ref.read(toastProvider.notifier).success(
            'أنت تستخدم أحدث إصدار (${next.currentVersion}) بالفعل.',
            title: 'التطبيق محدّث',
          );
        }
      }
    } on UpdateException catch (e) {
      if (!ref.mounted) return;
      if (!silent) {
        state = state.copyWith(
          phase: UpdatePhase.failed,
          errorMessage: e.message,
        );
        ref.read(toastProvider.notifier).error(e.message, title: 'فحص التحديثات');
      }
    } on Object catch (e) {
      if (!ref.mounted) return;
      if (!silent) {
        final String msg = 'تعذر الاتصال بخادم التحديثات: $e';
        state = state.copyWith(
          phase: UpdatePhase.failed,
          errorMessage: msg,
        );
        ref.read(toastProvider.notifier).error(msg, title: 'فحص التحديثات');
      }
    }
  }

  Future<void> downloadAvailable() async {
    final UpdateManifest? manifest = state.manifest;
    final UpdateAsset? asset = state.targetAsset;
    if (manifest == null || asset == null) return;
    if (state.phase == UpdatePhase.downloading) return;

    final int runId = ++_downloadRunId;
    state = state.copyWith(
      phase: UpdatePhase.downloading,
      downloadedBytes: 0,
      totalBytes: asset.sizeBytes,
      clearError: true,
      statusMessage: 'جاري تنزيل التحديث ${manifest.version}...',
      bannerDismissed: false,
    );

    try {
      final File file = await ref
          .read(updateServiceProvider)
          .downloadUpdate(
            manifest: manifest,
            asset: asset,
            isCancelled: () => _downloadRunId != runId,
            onProgress: (int done, int total) {
              if (!ref.mounted || _downloadRunId != runId) return;
              state = state.copyWith(downloadedBytes: done, totalBytes: total);
            },
          );
      if (!ref.mounted || _downloadRunId != runId) return;
      state = state.copyWith(
        phase: UpdatePhase.readyToInstall,
        downloadedFilePath: file.path,
        statusMessage: 'تم التنزيل والتحقق من SHA-256 بنجاح. جاهز للتثبيت.',
      );
      ref.read(toastProvider.notifier).success(
        'تم تنزيل التحديث ${manifest.version} والتحقق من سلامته بنجاح.',
        title: 'جاهز للتثبيت',
      );
    } on UpdateException catch (e) {
      if (!ref.mounted || _downloadRunId != runId) return;
      if (e.code == 'CANCELLED') {
        state = state.copyWith(
          phase: UpdatePhase.available,
          clearError: true,
          statusMessage: 'تم إلغاء التنزيل.',
        );
        return;
      }
      state = state.copyWith(
        phase: UpdatePhase.failed,
        errorMessage: e.message,
      );
    } on Object catch (e) {
      if (!ref.mounted || _downloadRunId != runId) return;
      state = state.copyWith(
        phase: UpdatePhase.failed,
        errorMessage: 'تعذر تنزيل التحديث: $e',
      );
    }
  }

  void cancelDownload() {
    _downloadRunId++;
    if (state.phase == UpdatePhase.downloading) {
      state = state.copyWith(
        phase: UpdatePhase.available,
        clearError: true,
        statusMessage: 'تم إلغاء التنزيل.',
      );
    }
  }

  Future<UpdateInstallOutcome> installNow({bool forceWhileActive = false}) async {
    if (state.phase == UpdatePhase.installing) {
      return UpdateInstallOutcome.failed;
    }
    final UpdateManifest? manifest = state.manifest;
    final UpdateAsset? asset = state.targetAsset;
    final String? path = state.downloadedFilePath;
    if (manifest == null || asset == null || path == null) {
      return UpdateInstallOutcome.noAsset;
    }

    state = state.copyWith(phase: UpdatePhase.installing, clearError: true);
    try {
      final UpdateInstallOutcome outcome = await ref
          .read(updateServiceProvider)
          .installVerifiedUpdate(
            manifest: manifest,
            asset: asset,
            file: File(path),
            forceWhileActive: forceWhileActive,
          );
      if (!ref.mounted) return outcome;
      if (outcome == UpdateInstallOutcome.deferredActiveSessions) {
        int liveCount = state.activeSessionsCount;
        try {
          liveCount = await ref.read(updateServiceProvider).activeSessionsCounter();
        } on Object {
          // Keep previously cached count if query fails.
        }
        if (!ref.mounted) return outcome;
        state = state.copyWith(
          phase: UpdatePhase.deferred,
          activeSessionsCount: liveCount,
          statusMessage:
              'يوجد $liveCount جلسة/فاتورة مفتوحة — جاهز للحفظ التلقائي والتثبيت.',
        );
      } else if (outcome == UpdateInstallOutcome.launched) {
        state = state.copyWith(
          phase: UpdatePhase.readyToInstall,
          statusMessage: 'تم أخذ لقطة أمان وتشغيل المثبّت بنجاح.',
        );
      }
      return outcome;
    } on UpdateException catch (e) {
      if (!ref.mounted) return UpdateInstallOutcome.failed;
      state = state.copyWith(phase: UpdatePhase.failed, errorMessage: e.message);
      return UpdateInstallOutcome.failed;
    } on Object catch (e) {
      if (!ref.mounted) return UpdateInstallOutcome.failed;
      state = state.copyWith(
        phase: UpdatePhase.failed,
        errorMessage: 'فشل تشغيل المثبّت: $e',
      );
      return UpdateInstallOutcome.failed;
    }
  }

  void deferAfterShift() {
    if (state.isForced) return;
    state = state.copyWith(
      phase: UpdatePhase.deferred,
      bannerDismissed: true,
      statusMessage: 'تم تأجيل التحديث لما بعد الوردية.',
    );
  }
}

final NotifierProvider<UpdateController, UpdateState> updateProvider =
    NotifierProvider<UpdateController, UpdateState>(UpdateController.new);
