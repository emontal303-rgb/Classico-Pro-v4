import 'dart:async';
import 'dart:io';

import 'package:classico_pro/core/backup/backup_cloud_storage.dart';
import 'package:classico_pro/core/backup/backup_engine.dart';
import 'package:classico_pro/core/backup/backup_models.dart';
import 'package:classico_pro/core/config/app_config.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/security/device_session_auth_service.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/security/license_service.dart';
import 'package:classico_pro/core/security/license_state_storage.dart';
import 'package:classico_pro/core/security/secure_kv_store.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/ui_services/connectivity_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Immutable snapshot of staggered auto-backup schedule state.
class BackupSchedulerState {
  const BackupSchedulerState({
    this.lastLocalUtc,
    this.lastCloudUtc,
    this.isRunning = false,
  });

  final DateTime? lastLocalUtc;
  final DateTime? lastCloudUtc;
  final bool isRunning;

  BackupSchedulerState copyWith({
    DateTime? lastLocalUtc,
    DateTime? lastCloudUtc,
    bool? isRunning,
  }) => BackupSchedulerState(
    lastLocalUtc: lastLocalUtc ?? this.lastLocalUtc,
    lastCloudUtc: lastCloudUtc ?? this.lastCloudUtc,
    isRunning: isRunning ?? this.isRunning,
  );
}

/// Pure helper deciding whether local or cloud staggered 6-hour backup is due.
///
/// Guarantees local and cloud backups NEVER run at the same time:
/// - Each runs every [backupInterval] (`6h`).
/// - Cloud runs strictly at least [cloudStaggerOffset] (`3h`) after local.
/// - If both happen to be overdue (e.g. after a long shutdown), local runs
///   first and cloud waits at least `3h` before uploading.
({bool runLocal, bool runCloud}) evaluateStaggeredBackupDue({
  required DateTime nowUtc,
  required DateTime? lastLocalUtc,
  required DateTime? lastCloudUtc,
  required bool canUploadCloud,
}) {
  const Duration interval = BackupScheduler.backupInterval;
  const Duration stagger = BackupScheduler.cloudStaggerOffset;

  final bool localDue =
      lastLocalUtc == null || nowUtc.difference(lastLocalUtc) >= interval;
  if (localDue) {
    return (runLocal: true, runCloud: false);
  }

  if (!canUploadCloud) {
    return (runLocal: false, runCloud: false);
  }

  final bool cloudIntervalElapsed =
      lastCloudUtc == null || nowUtc.difference(lastCloudUtc) >= interval;
  final bool staggeredFromLocal = nowUtc.difference(lastLocalUtc) >= stagger;
  return (runLocal: false, runCloud: cloudIntervalElapsed && staggeredFromLocal);
}

/// Riverpod v3 background scheduler for staggered 6-hour local & cloud
/// `.cbk.gz` backups with strict retention (`6` local + `6` cloud, oldest pruned).
class BackupScheduler extends Notifier<BackupSchedulerState> {
  static const Duration backupInterval = Duration(hours: 6);
  static const Duration cloudStaggerOffset = Duration(hours: 3);
  static const Duration initialBootDelay = Duration(minutes: 2);
  static const Duration tickInterval = Duration(minutes: 15);

  static const String _localLastKey = 'cp_auto_backup_local_ms_v1';
  static const String _cloudLastKey = 'cp_auto_backup_cloud_ms_v1';

  Timer? _bootTimer;
  Timer? _periodicTimer;
  bool _running = false;

  @override
  BackupSchedulerState build() {
    ref.onDispose(() {
      _bootTimer?.cancel();
      _periodicTimer?.cancel();
      _bootTimer = null;
      _periodicTimer = null;
    });
    return const BackupSchedulerState();
  }

  /// Starts staggered background checks (call strictly from real app boot).
  void start() {
    if (_bootTimer != null || _periodicTimer != null) return;
    _bootTimer = Timer(initialBootDelay, () {
      _bootTimer = null;
      if (ref.mounted) unawaited(runDueBackups());
    });
    _periodicTimer = Timer.periodic(tickInterval, (Timer _) {
      if (ref.mounted) unawaited(runDueBackups());
    });
  }

  /// Evaluates and executes at most ONE due backup (`local` OR `cloud`).
  Future<void> runDueBackups({DateTime? nowOverrideUtc}) async {
    if (_running || !ref.mounted) return;
    final LicenseState license = ref.read(licenseProvider);
    final StaffSession? staff = ref.read(activeStaffSessionProvider);
    if (!license.isAllowed || staff == null) return;

    _running = true;
    if (ref.mounted) state = state.copyWith(isRunning: true);
    try {
      final SecureKvStore vault = ref.read(secureKvStoreProvider);
      final DateTime nowUtc = (nowOverrideUtc ?? DateTime.now()).toUtc();
      final DateTime? lastLocal = await _readUtc(vault, _localLastKey);
      final DateTime? lastCloud = await _readUtc(vault, _cloudLastKey);

      final ConnectionSnapshot conn = ref.read(connectivityProvider);
      final bool isOnline =
          conn.kind == ConnectionStatusKind.online ||
          conn.kind == ConnectionStatusKind.weak;
      final bool canCloud =
          AppConfig.isCloudConfigured &&
          !license.isLinkedSubordinate &&
          isOnline;

      final ({bool runLocal, bool runCloud}) due = evaluateStaggeredBackupDue(
        nowUtc: nowUtc,
        lastLocalUtc: lastLocal,
        lastCloudUtc: lastCloud,
        canUploadCloud: canCloud,
      );

      if (!due.runLocal && !due.runCloud) return;

      final Directory support = await getApplicationSupportDirectory();
      final Directory root = Directory(p.join(support.path, 'backups'));

      if (due.runLocal) {
        final BackupEngine engine = BackupEngine(
          db: ref.read(appDatabaseProvider),
          backupRootDir: root,
        );
        await engine.createLocalBackup(
          tier: BackupTier.hourly,
          reason: 'auto_6h_local',
          tenantId: staff.tenantId,
          skipIfUnchanged: true,
        );
        await vault.write(_localLastKey, nowUtc.millisecondsSinceEpoch.toString());
        if (ref.mounted) state = state.copyWith(lastLocalUtc: nowUtc);
        return;
      }

      if (due.runCloud) {
        final String? token = await _resolveMasterToken(license);
        if (token == null || token.isEmpty) return;
        final SupabaseHttpBackupStorage storage = SupabaseHttpBackupStorage();
        try {
          final BackupEngine engine = BackupEngine(
            db: ref.read(appDatabaseProvider),
            backupRootDir: root,
            cloudStorage: storage,
          );
          await engine.uploadCloudBackup(
            tenantId: staff.tenantId,
            accessToken: token,
            tier: BackupTier.hourly,
            reason: 'auto_6h_cloud',
          );
          await vault.write(
            _cloudLastKey,
            nowUtc.millisecondsSinceEpoch.toString(),
          );
          if (ref.mounted) state = state.copyWith(lastCloudUtc: nowUtc);
        } finally {
          storage.dispose();
        }
      }
    } on Object catch (e) {
      debugPrint('BackupScheduler: skipped tick due to $e');
    } finally {
      _running = false;
      if (ref.mounted) state = state.copyWith(isRunning: false);
    }
  }

  Future<String?> _resolveMasterToken(LicenseState license) async {
    final DeviceSessionAuthService auth = ref.read(deviceSessionAuthProvider);
    final DeviceSessionToken? cached = await auth.readCachedSession();
    if (cached != null &&
        cached.accessToken.isNotEmpty &&
        !cached.needsRefresh) {
      return cached.accessToken;
    }
    final String? savedKey = await LicenseStateStorage(
      ref.read(secureKvStoreProvider),
    ).readLicenseKey();
    if (savedKey == null ||
        savedKey.isEmpty ||
        license.deviceSerial.isEmpty) {
      return null;
    }
    final DeviceSessionToken refreshed = await auth.exchangeMaster(
      deviceSerial: license.deviceSerial,
      licenseKey: savedKey,
    );
    return refreshed.accessToken;
  }

  static Future<DateTime?> _readUtc(SecureKvStore vault, String key) async {
    final String? raw = await vault.read(key);
    final int? ms = raw == null ? null : int.tryParse(raw.trim());
    if (ms == null || ms <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }
}

final NotifierProvider<BackupScheduler, BackupSchedulerState>
backupSchedulerProvider =
    NotifierProvider<BackupScheduler, BackupSchedulerState>(
      BackupScheduler.new,
    );
