import 'dart:async';

import 'package:classico_pro/core/config/app_config.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/security/device_session_auth_service.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/security/license_service.dart';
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

  @override
  SyncStatusSnapshot build() {
    ref.onDispose(() {
      _engine?.dispose();
      _realtime?.dispose();
      _remote?.dispose();
      _engine = null;
      _realtime = null;
      _remote = null;
    });
    return const SyncStatusSnapshot();
  }

  String? _cachedTenantId;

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
        return session.accessToken;
      },
      tenantIdProvider: _resolveTenantId,
      isOnlineProvider: () {
        final ConnectionSnapshot conn = ref.read(connectivityProvider);
        return conn.kind == ConnectionStatusKind.online ||
            conn.kind == ConnectionStatusKind.weak;
      },
      onDeviceRevoked: (String reason) async {
        await ref.read(licenseProvider.notifier).unlinkAndWipe();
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
