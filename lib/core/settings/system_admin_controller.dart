import 'dart:convert';
import 'dart:io';

import 'package:classico_pro/core/backup/backup_engine.dart';
import 'package:classico_pro/core/backup/backup_models.dart';
import 'package:classico_pro/core/backup/legacy_v3_importer.dart';
import 'package:classico_pro/core/backup/legacy_v3_transform.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/maintenance/cache_cleaner_models.dart';
import 'package:classico_pro/core/maintenance/smart_cache_cleaner.dart';
import 'package:classico_pro/core/operations/auth_controller.dart';
import 'package:classico_pro/core/security/access_control_service.dart';
import 'package:classico_pro/core/security/license_service.dart';
import 'package:classico_pro/core/security/rbac_catalog.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/sync/sync_controller.dart';
import 'package:classico_pro/core/ui_services/app_restart_service.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class SystemBackupCandidateVm {
  const SystemBackupCandidateVm({
    required this.file,
    required this.manifest,
  });

  final File file;
  final BackupManifest manifest;
}

class SystemAdminState {
  const SystemAdminState({
    this.isBusy = false,
    this.hiddenPages = const <String>{},
    this.cachePreview,
    this.lastCacheReport,
    this.backupCandidates = const <SystemBackupCandidateVm>[],
    this.archiveMonthsCutoff = 6,
    this.archivableSessionsCount = 0,
    this.statusMessage,
    this.errorMessage,
  });

  final bool isBusy;
  final Set<String> hiddenPages;
  final CacheCleanupPreview? cachePreview;
  final CacheCleanupReport? lastCacheReport;
  final List<SystemBackupCandidateVm> backupCandidates;
  final int archiveMonthsCutoff;
  final int archivableSessionsCount;
  final String? statusMessage;
  final String? errorMessage;

  SystemAdminState copyWith({
    bool? isBusy,
    Set<String>? hiddenPages,
    CacheCleanupPreview? cachePreview,
    CacheCleanupReport? lastCacheReport,
    List<SystemBackupCandidateVm>? backupCandidates,
    int? archiveMonthsCutoff,
    int? archivableSessionsCount,
    String? statusMessage,
    bool clearStatus = false,
    String? errorMessage,
    bool clearError = false,
  }) => SystemAdminState(
    isBusy: isBusy ?? this.isBusy,
    hiddenPages: hiddenPages ?? this.hiddenPages,
    cachePreview: cachePreview ?? this.cachePreview,
    lastCacheReport: lastCacheReport ?? this.lastCacheReport,
    backupCandidates: backupCandidates ?? this.backupCandidates,
    archiveMonthsCutoff: archiveMonthsCutoff ?? this.archiveMonthsCutoff,
    archivableSessionsCount: archivableSessionsCount ?? this.archivableSessionsCount,
    statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
    errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
  );
}

class SystemAdminController extends Notifier<SystemAdminState> {
  @override
  SystemAdminState build() => const SystemAdminState();

  AppDatabase get _db => ref.read(appDatabaseProvider);
  StaffSession? get _staff => ref.read(activeStaffSessionProvider);

  Future<BackupEngine> _backupEngine() async {
    final Directory support = await getApplicationSupportDirectory();
    return BackupEngine(
      db: _db,
      backupRootDir: Directory(p.join(support.path, 'backups')),
    );
  }

  Future<SmartCacheCleaner> _cleaner() async {
    final Directory temp = await getTemporaryDirectory();
    return SmartCacheCleaner(
      db: _db,
      outbox: ref.read(syncOutboxStoreProvider),
      tempExportsDir: Directory(p.join(temp.path, 'classico_exports')),
    );
  }

  Future<void> refresh() async {
    final StaffSession? session = _staff;
    if (session == null) return;
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final TenantRow? tenant = await (_db.select(
        _db.tenants,
      )..where(($TenantsTable t) => t.id.equals(session.tenantId))).getSingleOrNull();
      final Set<String> hidden = _decodeHidden(tenant?.pageVisibilityJson);
      ref.read(hiddenSystemPagesProvider.notifier).setHidden(hidden);

      final CacheCleanupPreview preview = await (await _cleaner()).preview();
      final List<SystemBackupCandidateVm> candidates = await _loadCandidates();
      final int archivable = await _countOldSessions(
        session.tenantId,
        state.archiveMonthsCutoff,
      );

      if (!ref.mounted) return;
      state = state.copyWith(
        isBusy: false,
        hiddenPages: hidden,
        cachePreview: preview,
        backupCandidates: candidates,
        archivableSessionsCount: archivable,
      );
    } on Exception catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isBusy: false,
        errorMessage: 'تعذر تحميل إعدادات النظام: $e',
      );
    }
  }

  Future<void> togglePageVisibility(String key, bool isVisible) async {
    final StaffSession? session = _staff;
    if (session == null || !session.isAdmin) return;
    if (!RbacCatalog.toggleableVisibilityKeys.contains(key)) return;
    final Set<String> next = Set<String>.from(state.hiddenPages);
    if (isVisible) {
      next.remove(key);
    } else {
      next.add(key);
    }
    await (_db.update(_db.tenants)
          ..where(($TenantsTable t) => t.id.equals(session.tenantId)))
        .write(
      TenantsCompanion(
        pageVisibilityJson: Value<String>(jsonEncode(next.toList())),
        updatedAt: Value<DateTime>(DateTime.now().toUtc()),
      ),
    );
    ref.read(hiddenSystemPagesProvider.notifier).setHidden(next);
    state = state.copyWith(hiddenPages: next);
    ref.read(toastProvider.notifier).success(
      isVisible ? 'تم إظهار الصفحة فوراً.' : 'تم إخفاء الصفحة فوراً.',
      title: 'ظهور الصفحات',
    );
  }

  Future<void> setArchiveCutoffMonths(int months) async {
    final StaffSession? session = _staff;
    if (session == null) return;
    final int count = await _countOldSessions(session.tenantId, months);
    state = state.copyWith(
      archiveMonthsCutoff: months,
      archivableSessionsCount: count,
    );
  }

  Future<void> runSmartCacheClean() async {
    state = state.copyWith(isBusy: true, clearError: true, clearStatus: true);
    try {
      final SmartCacheCleaner cleaner = await _cleaner();
      final CacheCleanupReport report = await cleaner.clean();
      final CacheCleanupPreview preview = await cleaner.preview();
      if (!ref.mounted) return;
      final String msg =
          'تم التنظيف بنجاح — تم تحرير ${(report.bytesFreed / 1024).toStringAsFixed(1)} KB وحذف ${report.syncedOutboxRowsPurged} سجل مزامنة مكتمل.';
      state = state.copyWith(
        isBusy: false,
        lastCacheReport: report,
        cachePreview: preview,
        statusMessage: msg,
      );
      ref.read(toastProvider.notifier).success(msg, title: 'تنظيف الكاش');
    } on Exception catch (e) {
      if (!ref.mounted) return;
      final String msg = 'فشل التنظيف: $e';
      state = state.copyWith(isBusy: false, errorMessage: msg);
      ref.read(toastProvider.notifier).error(msg, title: 'تنظيف الكاش');
    }
  }

  Future<void> createLocalBackupNow() async {
    final StaffSession? session = _staff;
    if (session == null) return;
    state = state.copyWith(isBusy: true, clearError: true, clearStatus: true);
    try {
      final BackupEngine engine = await _backupEngine();
      final BackupResult res = await engine.createLocalBackup(
        tier: BackupTier.daily,
        reason: 'manual_settings_backup',
        tenantId: session.tenantId,
        skipIfUnchanged: false,
      );
      final List<SystemBackupCandidateVm> candidates = await _loadCandidates();
      if (!ref.mounted) return;
      final String msg =
          'تم حفظ النسخة الاحتياطية المضغوطة (.cbk.gz): ${(res.compressedBytes / 1024).toStringAsFixed(1)} KB';
      state = state.copyWith(
        isBusy: false,
        backupCandidates: candidates,
        statusMessage: msg,
      );
      ref.read(toastProvider.notifier).success(msg, title: 'نسخة احتياطية');
    } on Exception catch (e) {
      if (!ref.mounted) return;
      final String msg = 'فشل إنشاء النسخة الاحتياطية: $e';
      state = state.copyWith(isBusy: false, errorMessage: msg);
      ref.read(toastProvider.notifier).error(msg, title: 'نسخة احتياطية');
    }
  }

  Future<String?> restoreFromFile(File file) async {
    final StaffSession? session = _staff;
    if (session == null || !session.isAdmin) {
      return 'الاستعادة متاحة للمدير فقط.';
    }
    state = state.copyWith(isBusy: true, clearError: true, clearStatus: true);
    try {
      final BackupEngine engine = await _backupEngine();
      final RestoreResult res = await engine.restoreFromFile(file);
      await refresh();
      if (!ref.mounted) return null;
      final String msg = 'تمت الاستعادة بنجاح (${res.restoredRecords} سجل).';
      state = state.copyWith(
        isBusy: false,
        statusMessage: msg,
      );
      ref.read(toastProvider.notifier).success(msg, title: 'استعادة البيانات');
      return null;
    } on Exception catch (e) {
      if (!ref.mounted) return e.toString();
      final String msg = 'فشلت الاستعادة: $e';
      state = state.copyWith(isBusy: false, errorMessage: msg);
      ref.read(toastProvider.notifier).error(msg, title: 'استعادة البيانات');
      return e.toString();
    }
  }

  /// Imports a user-selected backup file from local storage:
  /// - `.cbk.gz` (Classico Pro v4 compressed backup) -> [BackupEngine.restoreFromFile]
  /// - `.json` (Legacy Classico V3 `database.json`) -> [LegacyV3Importer.importFromFile]
  Future<({String? summary, String? error})> importLocalBackupFile(
    File file,
  ) async {
    final StaffSession? session = _staff;
    if (session == null || !session.isAdmin) {
      return (summary: null, error: 'الاستيراد متاح للمدير فقط.');
    }
    state = state.copyWith(isBusy: true, clearError: true, clearStatus: true);
    try {
      final String lower = file.path.toLowerCase();
      final BackupEngine engine = await _backupEngine();
      if (lower.endsWith('.json')) {
        final Directory support = await getApplicationSupportDirectory();
        final LegacyV3Importer importer = LegacyV3Importer(
          db: _db,
          backupEngine: engine,
          brandingRootDir: support,
        );
        final LegacyV3ImportReport rep = await importer.importFromFile(
          file: file,
          targetSerial: ref.read(licenseProvider).deviceSerial,
          currentTenantId: session.tenantId,
        );
        final String summary = rep.toArabicSummary();
        ref.read(authProvider.notifier).logout();
        await ref.read(authProvider.notifier).hydrate();
        if (ref.mounted) state = state.copyWith(isBusy: false, statusMessage: summary);
        ref.read(toastProvider.notifier).success('$summary\nسيتم إعادة تشغيل البرنامج تلقائياً...', title: 'استيراد نسخة احتياطية');
        AppRestartService.scheduleRestart(delay: const Duration(milliseconds: 2200));
        return (summary: summary, error: null);
      }
      final RestoreResult res = await engine.restoreFromFile(file);
      await refresh();
      final String summary = 'تمت استعادة النسخة بنجاح (${res.restoredRecords} سجل). سيتم إعادة تشغيل البرنامج تلقائياً...';
      if (ref.mounted) state = state.copyWith(isBusy: false, statusMessage: summary);
      ref.read(toastProvider.notifier).success(summary, title: 'استعادة البيانات');
      AppRestartService.scheduleRestart();
      return (summary: summary, error: null);
    } on Exception catch (e) {
      final String msg = 'فشل استيراد النسخة: $e';
      if (ref.mounted) state = state.copyWith(isBusy: false, errorMessage: msg);
      return (summary: null, error: msg);
    } on StateError catch (e) {
      if (ref.mounted) state = state.copyWith(isBusy: false, errorMessage: e.message);
      return (summary: null, error: e.message);
    }
  }

  /// 3-step verified factory reset (`RESET` text confirmation required by UI).
  /// Always saves a pre-reset `.cbk.gz` safety snapshot before wiping!
  Future<String?> performFactoryReset(String confirmationWord) async {
    final StaffSession? session = _staff;
    if (session == null || !session.isAdmin) return 'إعادة ضبط المصنع متاحة للمدير فقط.';
    if (confirmationWord.trim() != 'RESET') return 'يجب كتابة كلمة RESET بالإنجليزية بالضبط للتأكيد.';
    state = state.copyWith(isBusy: true, clearError: true, clearStatus: true);
    try {
      final BackupEngine engine = await _backupEngine();
      await engine.createPreRiskySnapshot(
        reason: 'pre_factory_reset',
        tenantId: session.tenantId,
      );
      await _db.wipeAllTenantData();
      ref.read(hiddenSystemPagesProvider.notifier).setHidden(const <String>{});
      ref.read(readOnlyBranchViewProvider.notifier).setReadOnly(false);
      ref.read(authProvider.notifier).logout();
      await ref.read(authProvider.notifier).hydrate();
      const String okMsg = 'تمت إعادة ضبط المصنع بنجاح. سيتم إعادة تشغيل البرنامج تلقائياً...';
      if (ref.mounted) state = state.copyWith(isBusy: false, statusMessage: okMsg);
      ref.read(toastProvider.notifier).success(okMsg, title: 'ضبط المصنع');
      AppRestartService.scheduleRestart();
      return null;
    } on Exception catch (e) {
      if (ref.mounted) {
        state = state.copyWith(
          isBusy: false,
          errorMessage: 'تعذرت إعادة ضبط المصنع: $e',
        );
      }
      return e.toString();
    }
  }

  Future<List<SystemBackupCandidateVm>> _loadCandidates() async {
    final BackupEngine engine = await _backupEngine();
    final List<File> files = await engine.listLocalBackupFiles();
    final List<SystemBackupCandidateVm> out = <SystemBackupCandidateVm>[];
    for (final File f in files.take(20)) {
      try {
        final BackupManifest m = await engine.verifyBackupFile(f);
        out.add(SystemBackupCandidateVm(file: f, manifest: m));
      } on Exception {
        continue;
      }
    }
    return out;
  }

  Future<int> _countOldSessions(String tenantId, int months) async {
    final DateTime cutoff = DateTime.now()
        .toUtc()
        .subtract(Duration(days: months * 30));
    final QueryRow row = await _db
        .customSelect(
          'SELECT COUNT(*) AS cnt FROM sessions '
          "WHERE tenant_id = ? AND deleted_at IS NULL AND status = 'closed' AND created_at < ?;",
          variables: <Variable<Object>>[
            Variable.withString(tenantId),
            Variable.withString(cutoff.toIso8601String()),
          ],
        )
        .getSingle();
    return row.read<int>('cnt');
  }

  Set<String> _decodeHidden(String? rawJson) {
    if (rawJson == null || rawJson.trim().isEmpty) return const <String>{};
    try {
      final Object? decoded = jsonDecode(rawJson);
      if (decoded is List) {
        return decoded
            .whereType<String>()
            .where(RbacCatalog.toggleableVisibilityKeys.contains)
            .toSet();
      }
    } on FormatException {
      return const <String>{};
    }
    return const <String>{};
  }
}

final NotifierProvider<SystemAdminController, SystemAdminState>
systemAdminProvider =
    NotifierProvider<SystemAdminController, SystemAdminState>(
      SystemAdminController.new,
    );
