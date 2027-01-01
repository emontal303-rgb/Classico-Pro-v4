import 'dart:async';

import 'package:classico_pro/core/config/app_config.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/security/device_session_auth_service.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/security/license_service.dart';
import 'package:classico_pro/core/security/license_state_storage.dart';
import 'package:classico_pro/core/security/secure_kv_store.dart';
import 'package:classico_pro/core/sync/sync_models.dart';
import 'package:classico_pro/core/sync/sync_outbox_store.dart';
import 'package:classico_pro/core/sync/sync_queue_engine.dart';
import 'package:classico_pro/core/sync/sync_remote_transport.dart';
import 'package:classico_pro/core/sync/tenant_realtime_client.dart';
import 'package:classico_pro/core/ui_services/connectivity_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shared `SyncOutboxStore` backed by the singleton `AppDatabase`.
final Provider<SyncOutboxStore> syncOutboxStoreProvider =
    Provider<SyncOutboxStore>((Ref ref) {
      final AppDatabase db = ref.watch(appDatabaseProvider);
      return SyncOutboxStore(db);
    });

/// Riverpod v3 `Notifier` exposing live sync queue counts, dead-letter items,
/// progress, Realtime status, and manual/retry actions for Desktop & Mobile
/// `Sync Center` UIs.
class SyncController extends Notifier<SyncStatusSnapshot> {
  SyncQueueEngine? _engine;
  SupabaseHttpSyncTransport? _remote;
  SupabaseTenantRealtimeTransport? _realtime;
  ProviderSubscription<ConnectionSnapshot>? _connectivitySub;
  bool _autoSyncStarted = false;

  @override
  SyncStatusSnapshot build() {
    ref.onDispose(() {
      _connectivitySub?.close();
      _connectivitySub = null;
      _engine?.dispose();
      _realtime?.dispose();
      _remote?.dispose();
      _engine = null;
      _realtime = null;
      _remote = null;
      _autoSyncStarted = false;
    });
    return const SyncStatusSnapshot();
  }

  String? _cachedTenantId;
  void Function(Set<String> tables)? _onDataPulled;

  /// Registers a lightweight callback invoked whenever remote delta rows arrive.
  void setOnDataPulledListener(void Function(Set<String> tables)? listener) {
    _onDataPulled = listener;
  }

  String? _resolveTenantId() {
    final LicenseState license = ref.read(licenseProvider);
    return license.inheritedTenantId ?? _cachedTenantId;
  }

  /// Hydrates cached tenant ID for Master devices whose JWT lives in secure storage.
  Future<String?> _hydrateTenantId() async {
    final String? immediate = _resolveTenantId();
    if (immediate != null && immediate.isNotEmpty) return immediate;
    final DeviceSessionToken? session = await ref
        .read(deviceSessionAuthProvider)
        .readCachedSession();
    final String? fromSession = session?.tenantId;
    if (fromSession != null && fromSession.isNotEmpty) {
      _cachedTenantId = fromSession;
      return fromSession;
    }
    return null;
  }

  SyncQueueEngine _ensureEngine() {
    final SyncQueueEngine? existing = _engine;
    if (existing != null) return existing;

    final DeviceSessionAuthService auth = ref.read(deviceSessionAuthProvider);
    final SupabaseHttpSyncTransport remote = SupabaseHttpSyncTransport();
    final SupabaseTenantRealtimeTransport realtime =
        SupabaseTenantRealtimeTransport(
          accessTokenProvider: () async =>
              (await auth.readCachedSession())?.accessToken,
          onConnectionChanged: (bool connected) {
            if (ref.mounted) {
              state = state.copyWith(realtimeConnected: connected);
            }
          },
        );
    final SyncQueueEngine engine = SyncQueueEngine(
      db: ref.read(appDatabaseProvider),
      outbox: ref.read(syncOutboxStoreProvider),
      remote: remote,
      realtime: realtime,
      tokenProvider: () async {
        if (!AppConfig.isCloudConfigured) return null;
        final DeviceSessionToken? session = await auth.readCachedSession();
        if (session == null || session.accessToken.isEmpty) return null;
        if (!session.needsRefresh) return session.accessToken;
        final LicenseState license = ref.read(licenseProvider);
        if (license.isLinkedSubordinate) {
          final DeviceSessionToken refreshed = await auth.exchangeLinked(
            deviceSerial: license.deviceSerial,
          );
          return refreshed.accessToken;
        }
        // Master device MUST refresh its 15-min JWT using its saved CP1 key!
        final String? savedKey = await LicenseStateStorage(
          ref.read(secureKvStoreProvider),
        ).readLicenseKey();
        if (savedKey != null && savedKey.isNotEmpty) {
          try {
            final DeviceSessionToken refreshed = await auth.exchangeMaster(
              deviceSerial: license.deviceSerial,
              licenseKey: savedKey,
            );
            return refreshed.accessToken;
          } on Object {
            // Never wipe Master data on transient refresh failure; retry later.
            return null;
          }
        }
        return null;
      },
      tenantIdProvider: _resolveTenantId,
      isOnlineProvider: () {
        final ConnectionSnapshot conn = ref.read(connectivityProvider);
        return conn.kind == ConnectionStatusKind.online ||
            conn.kind == ConnectionStatusKind.weak;
      },
      onDeviceRevoked: (String reason) async {
        final LicenseState license = ref.read(licenseProvider);
        // CRITICAL SAFETY: NEVER wipe a Master PC's local database from sync!
        // Only a revoked subordinate device gets unlinked & wiped.
        if (license.isLinkedSubordinate) {
          await ref.read(licenseProvider.notifier).unlinkAndWipe();
        } else {
          unawaited(ref.read(licenseProvider.notifier).initialize());
        }
        if (ref.mounted) {
          state = SyncStatusSnapshot(lastError: reason);
        }
      },
      onPermissionsUpdated: () async {
        await ref.read(licenseProvider.notifier).initialize();
      },
      onLicenseChanged: () async {
        await ref.read(licenseProvider.notifier).initialize();
      },
      enableAutoEnqueue: true,
      onDataPulled: (Set<String> tables) {
        if (!ref.mounted) return;
        _onDataPulled?.call(tables);
      },
      onProgress: (int done, int total) {
        if (ref.mounted) {
          state = state.copyWith(progressDone: done, progressTotal: total);
        }
      },
    );

    _remote = remote;
    _realtime = realtime;
    _engine = engine;
    return engine;
  }

  /// Refreshes outbox counts & dead-letter items from local Drift SQLite.
  Future<void> refreshCounts({String? tenantIdOverride}) async {
    final String? tenantId = tenantIdOverride ?? await _hydrateTenantId();
    if (tenantId == null || tenantId.isEmpty) return;
    final SyncStatusSnapshot snap = await ref
        .read(syncOutboxStoreProvider)
        .loadSnapshot(
          tenantId,
          isSyncing: _engine?.isRunning ?? false,
          realtimeConnected: _realtime?.isConnected ?? false,
          lastSyncedAtUtc: _engine?.lastSyncedAtUtc ?? state.lastSyncedAtUtc,
          lastError: state.lastError,
        );
    if (ref.mounted) {
      state = snap;
    }
  }

  /// Starts automatic Realtime listening + connectivity-triggered delta sync.
  /// Idempotent and safe when cloud is not yet configured (stays offline cleanly).
  Future<void> startAutoSync() async {
    if (_autoSyncStarted || !AppConfig.isCloudConfigured) return;
    _autoSyncStarted = true;

    _connectivitySub ??= ref.listen<ConnectionSnapshot>(
      connectivityProvider,
      (ConnectionSnapshot? prev, ConnectionSnapshot next) {
        final bool wasOnline =
            prev != null &&
            (prev.kind == ConnectionStatusKind.online ||
                prev.kind == ConnectionStatusKind.weak);
        final bool isNowOnline =
            next.kind == ConnectionStatusKind.online ||
            next.kind == ConnectionStatusKind.weak;
        if (!wasOnline && isNowOnline) {
          unawaited(_connectAndSync());
        }
      },
    );

    await _connectAndSync();
  }

  Future<void> _connectAndSync() async {
    if (!AppConfig.isCloudConfigured || !ref.mounted) return;
    final String? tenantId = await _hydrateTenantId();
    if (tenantId == null || tenantId.isEmpty || !ref.mounted) return;
    final SyncQueueEngine engine = _ensureEngine();
    final String serial = ref.read(licenseProvider).deviceSerial;
    try {
      await engine.startRealtime(currentDeviceSerial: serial);
    } on Object {
      // Realtime best-effort; delta sync still runs below.
    }
    if (ref.mounted) {
      unawaited(syncNow());
    }
  }

  /// Schedules a debounced push+pull after any local business mutation.
  void scheduleSyncAfterLocalWrite() {
    if (!AppConfig.isCloudConfigured) return;
    final SyncQueueEngine? engine = _engine;
    if (engine != null) {
      engine.notifyLocalChange();
    } else {
      unawaited(_connectAndSync());
    }
  }

  /// Triggers an immediate push+pull cycle if cloud & network are ready.
  Future<SyncCycleResult> syncNow() async {
    if (!AppConfig.isCloudConfigured) {
      state = state.copyWith(
        lastError: 'السحابة غير مهيأة محلياً بعد (وضع أوفلاين).',
      );
      return const SyncCycleResult(skippedBecauseOffline: true);
    }
    await _hydrateTenantId();
    final SyncQueueEngine engine = _ensureEngine();
    state = state.copyWith(isSyncing: true, clearError: true);
    final SyncCycleResult result = await engine.syncNow();
    if (ref.mounted) {
      await refreshCounts();
      state = state.copyWith(
        isSyncing: false,
        lastError: result.errorMessage,
        clearError: result.errorMessage == null,
        progressDone: 0,
        progressTotal: 0,
      );
    }
    return result;
  }

  Future<void> retryDeadLetter(String mutationId) async {
    await ref.read(syncOutboxStoreProvider).retryDeadLetter(mutationId);
    await refreshCounts();
  }

  Future<void> retryAllDeadLetters() async {
    final String? tenantId = await _hydrateTenantId();
    if (tenantId == null || tenantId.isEmpty) return;
    await ref.read(syncOutboxStoreProvider).retryAllDeadLetters(tenantId);
    await refreshCounts();
  }

  Future<String> exportDeadLettersJson() async {
    final String? tenantId = await _hydrateTenantId();
    if (tenantId == null || tenantId.isEmpty) return '{"items": []}';
    return ref.read(syncOutboxStoreProvider).exportDeadLettersJson(tenantId);
  }
}

final NotifierProvider<SyncController, SyncStatusSnapshot> syncProvider =
    NotifierProvider<SyncController, SyncStatusSnapshot>(SyncController.new);
