import 'dart:async';

import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/sync/sync_delta_applier.dart';
import 'package:classico_pro/core/sync/sync_engine_helpers.dart';
import 'package:classico_pro/core/sync/sync_models.dart';
import 'package:classico_pro/core/sync/sync_outbox_hook.dart';
import 'package:classico_pro/core/sync/sync_outbox_store.dart';
import 'package:classico_pro/core/sync/sync_remote_transport.dart';
import 'package:classico_pro/core/sync/sync_table_catalog.dart';
import 'package:classico_pro/core/sync/tenant_realtime_client.dart';

/// Next-Gen Offline-First Sync Coordinator.
///
/// Guarantees:
/// - Single-flight mutex (`_isRunning` prevents overlapping sync cycles).
/// - Causal-order batched RPC pushes (<= 50 ops per call).
/// - Explicit-column delta pulls (`limit 200`, keyset cursor tie-break).
/// - Zero silent data loss (permanent failures move to `needs_review` DLQ).
/// - Lightweight private Realtime broadcast signals (`tenant:<tenant_id>`).
/// - Immediate stop + revocation callback on `401`/`403` from server.
class SyncQueueEngine {
  SyncQueueEngine({
    required AppDatabase db,
    required this.outbox,
    required this.remote,
    required this.realtime,
    required this.tokenProvider,
    required this.tenantIdProvider,
    required this.isOnlineProvider,
    this.onDeviceRevoked,
    this.onPermissionsUpdated,
    this.onLicenseChanged,
    this.onDataPulled,
    this.onProgress,
    this.enableAutoEnqueue = false,
    DateTime Function()? clock,
  }) : _db = db,
       _applier = SyncDeltaApplier(db, outbox),
       _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final SyncOutboxStore outbox;
  final SyncRemoteTransport remote;
  final TenantRealtimeTransport realtime;
  final Future<String?> Function() tokenProvider;
  final String? Function() tenantIdProvider;
  final bool Function() isOnlineProvider;
  final Future<void> Function(String reason)? onDeviceRevoked;
  final Future<void> Function()? onPermissionsUpdated;
  final Future<void> Function()? onLicenseChanged;
  final void Function(Set<String> tables)? onDataPulled;
  final void Function(int done, int total)? onProgress;
  final bool enableAutoEnqueue;
  final SyncDeltaApplier _applier;
  final DateTime Function() _clock;

  bool _isRunning = false;
  bool _rerunQueued = false;
  bool _isPaused = false;
  bool _disposed = false;
  StreamSubscription<TenantRealtimeSignal>? _signalSub;
  Timer? _debounceTimer;
  DateTime? _lastSyncedAtUtc;

  bool get isRunning => _isRunning;
  bool get isPaused => _isPaused;
  DateTime? get lastSyncedAtUtc => _lastSyncedAtUtc;

  void pause() => _isPaused = true;
  void resume() => _isPaused = false;

  /// Debounces rapid local mutations (400ms) into a single batched push+pull
  /// cycle so normal cashier typing/clicks never flood Supabase.
  void notifyLocalChange({Duration debounce = const Duration(milliseconds: 400)}) {
    if (_disposed || _isPaused || !isOnlineProvider()) return;
    _debounceTimer?.cancel();
    _debounceTimer = Timer(debounce, () {
      if (!_disposed && !_isPaused && isOnlineProvider()) {
        unawaited(syncNow());
      }
    });
  }

  /// Connects to private Realtime channel `tenant:<tenant_id>` and listens
  /// for lightweight cross-device signals (`Master <-> Sub <-> Sub`).
  Future<void> startRealtime({required String currentDeviceSerial}) async {
    final String? tenantId = tenantIdProvider();
    final String? token = await tokenProvider();
    if (tenantId == null || tenantId.isEmpty || token == null || token.isEmpty) {
      return;
    }
    await _signalSub?.cancel();
    _signalSub = realtime.signals.listen((TenantRealtimeSignal signal) {
      if (signal.tenantId != tenantId) return; // Defense-in-depth drop.
      unawaited(_handleSignal(signal, currentDeviceSerial));
    });
    await realtime.connect(tenantId: tenantId, accessToken: token);
  }

  Future<void> stopRealtime() async {
    await _signalSub?.cancel();
    _signalSub = null;
    await realtime.disconnect();
  }

  Future<void> _handleSignal(
    TenantRealtimeSignal signal,
    String currentDeviceSerial,
  ) async {
    switch (signal.type) {
      case TenantSignalType.deviceRevoked:
        final String? target = signal.targetDeviceSerial?.trim().toUpperCase();
        if (target == null ||
            target.isEmpty ||
            target == currentDeviceSerial.trim().toUpperCase()) {
          await stopRealtime();
          await onDeviceRevoked?.call('تم فك ارتباط هذا الجهاز من المالك.');
        }
      case TenantSignalType.permissionsUpdated:
        await onPermissionsUpdated?.call();
      case TenantSignalType.licenseStatusChanged:
        await onLicenseChanged?.call();
      case TenantSignalType.dataChanged:
        if (!_isPaused && isOnlineProvider()) {
          unawaited(syncNow(tablesOverride: signal.table != null
              ? <String>[signal.table!]
              : null));
        }
    }
  }

  /// Runs a full push-then-pull sync cycle guarded by a single-flight mutex.
  Future<SyncCycleResult> syncNow({List<String>? tablesOverride}) async {
    if (_disposed || _isPaused || !isOnlineProvider()) {
      return const SyncCycleResult(skippedBecauseOffline: true);
    }
    if (_isRunning) {
      _rerunQueued = true;
      return const SyncCycleResult(skippedBecauseBusy: true);
    }

    _isRunning = true;
    int pushedApplied = 0;
    int pushedDuplicate = 0;
    int pushedConflict = 0;
    int pushedRetry = 0;
    int pushedDeadLetter = 0;
    int pulledRows = 0;
    final Set<String> touchedTables = <String>{};

    try {
      final String? tenantId = tenantIdProvider();
      if (tenantId == null || tenantId.isEmpty) {
        return const SyncCycleResult(
          errorMessage: 'الجهاز غير مرتبط بمشترك نشط حالياً.',
        );
      }

      final String? accessToken = await tokenProvider();
      if (accessToken == null || accessToken.isEmpty) {
        return const SyncCycleResult(skippedBecauseOffline: true);
      }

      await outbox.recoverStuckInFlight(tenantId);

      // 0. Scan local dirty rows across all tables when auto-enqueue is enabled.
      if (enableAutoEnqueue) {
        await SyncOutboxHook.enqueueDirtyRows(
          db: _db,
          outbox: outbox,
          tenantId: tenantId,
        );
      }

      // 1. Batched causal-order push loop (<= 50 ops per RPC).
      while (!_isPaused && isOnlineProvider()) {
        final List<SyncOutboxRow> batch = await outbox.claimNextBatch(
          tenantId,
          limit: SyncTableCatalog.maxBatchSize,
        );
        if (batch.isEmpty) break;

        final List<Map<String, dynamic>> wireOps = <Map<String, dynamic>>[];
        final Map<String, SyncOutboxRow> byId = <String, SyncOutboxRow>{};
        for (final SyncOutboxRow row in batch) {
          byId[row.mutationId] = row;
          wireOps.add(<String, dynamic>{
            'mutation_id': row.mutationId,
            'entity_type': row.entityType,
            'entity_id': row.entityId,
            'operation': row.operation,
            'payload': SyncEngineHelpers.decodeJsonObject(row.payloadJson),
          });
        }

        final SyncBatchResponse response;
        try {
          response = await remote.pushBatch(
            accessToken: accessToken,
            ops: wireOps,
          );
        } on SyncException catch (e) {
          if (e.isAuthRevoked) {
            await outbox.releaseBatchToPending(byId.keys);
            await stopRealtime();
            await onDeviceRevoked?.call(e.message);
            return SyncCycleResult(
              revokedByServer: true,
              errorMessage: e.message,
            );
          }
          for (final SyncOutboxRow row in batch) {
            final SyncOutboxStatus status = await outbox.markFailed(
              row: row,
              errorMessage: e.message,
              retryable: e.isRetryable,
            );
            if (status == SyncOutboxStatus.needsReview) {
              pushedDeadLetter++;
            } else {
              pushedRetry++;
            }
          }
          break;
        } on Object catch (e) {
          for (final SyncOutboxRow row in batch) {
            final SyncOutboxStatus status = await outbox.markFailed(
              row: row,
              errorMessage: e.toString(),
              retryable: true,
            );
            if (status == SyncOutboxStatus.needsReview) {
              pushedDeadLetter++;
            } else {
              pushedRetry++;
            }
          }
          break;
        }

        final Set<String> seenIds = <String>{};
        for (final SyncOpOutcome outcome in response.outcomes) {
          final SyncOutboxRow? row = byId[outcome.mutationId];
          if (row == null) continue;
          seenIds.add(outcome.mutationId);
          switch (outcome.kind) {
            case SyncOpOutcomeKind.applied:
              await outbox.markSynced(row.mutationId);
              pushedApplied++;
              touchedTables.add(row.entityType);
            case SyncOpOutcomeKind.duplicate:
              await outbox.markSynced(row.mutationId);
              pushedDuplicate++;
            case SyncOpOutcomeKind.conflict:
              // Server wins on closed state / higher version; mark synced and
              // pull fresh delta immediately for that table.
              await outbox.markSynced(row.mutationId);
              pushedConflict++;
              touchedTables.add(row.entityType);
            case SyncOpOutcomeKind.error:
              final SyncOutboxStatus status = await outbox.markFailed(
                row: row,
                errorMessage: outcome.message ?? outcome.code ?? 'SERVER_ERROR',
                retryable: outcome.retryable,
              );
              if (status == SyncOutboxStatus.needsReview) {
                pushedDeadLetter++;
              } else {
                pushedRetry++;
              }
          }
        }

        // Release any row omitted from malformed server response safely.
        final Iterable<String> missing = byId.keys.where(
          (String id) => !seenIds.contains(id),
        );
        if (missing.isNotEmpty) {
          await outbox.releaseBatchToPending(missing);
        }
        onProgress?.call(pushedApplied + pushedDuplicate, batch.length);
      }

      // 2. Notify peer devices on private channel (signal only, ZERO PII).
      if (touchedTables.isNotEmpty) {
        final String? firstTable = touchedTables.length == 1
            ? touchedTables.first
            : null;
        try {
          await realtime.broadcastSignal(
            TenantRealtimeSignal(
              type: TenantSignalType.dataChanged,
              tenantId: tenantId,
              table: firstTable,
              updatedAtUtc: _clock().toUtc(),
            ),
          );
        } on Object {
          // Realtime broadcast is best-effort; peers still catch up via delta pull.
        }
      }

      // 3. Explicit-column delta pull (`limit 200`, keyset cursor tie-break).
      final List<SyncTableSpec> specs = tablesOverride == null
          ? SyncTableCatalog.pullTables
          : tablesOverride
                .map((String name) => SyncTableCatalog.byName[name])
                .whereType<SyncTableSpec>()
                .toList(growable: false);

      int tablesDone = 0;
      final Set<String> pulledTables = <String>{};
      for (final SyncTableSpec spec in specs) {
        if (_isPaused || !isOnlineProvider()) break;
        final int got = await SyncEngineHelpers.pullTableDeltas(
          db: _db,
          outbox: outbox,
          remote: remote,
          applier: _applier,
          tenantId: tenantId,
          accessToken: accessToken,
          spec: spec,
          enableAutoEnqueue: enableAutoEnqueue,
        );
        if (got > 0) {
          pulledRows += got;
          pulledTables.add(spec.tableName);
        }
        tablesDone++;
        onProgress?.call(tablesDone, specs.length);
      }

      if (pulledTables.isNotEmpty) {
        onDataPulled?.call(pulledTables);
      }

      _lastSyncedAtUtc = _clock().toUtc();
      return SyncCycleResult(
        pushedApplied: pushedApplied,
        pushedDuplicate: pushedDuplicate,
        pushedConflict: pushedConflict,
        pushedRetry: pushedRetry,
        pushedDeadLetter: pushedDeadLetter,
        pulledRows: pulledRows,
      );
    } on SyncException catch (e) {
      if (e.isAuthRevoked) {
        await stopRealtime();
        await onDeviceRevoked?.call(e.message);
        return SyncCycleResult(revokedByServer: true, errorMessage: e.message);
      }
      return SyncCycleResult(
        pushedApplied: pushedApplied,
        pushedDuplicate: pushedDuplicate,
        pushedConflict: pushedConflict,
        pushedRetry: pushedRetry,
        pushedDeadLetter: pushedDeadLetter,
        pulledRows: pulledRows,
        errorMessage: e.message,
      );
    } finally {
      _isRunning = false;
      if (_rerunQueued && !_disposed && !_isPaused && isOnlineProvider()) {
        _rerunQueued = false;
        unawaited(syncNow());
      }
    }
  }

  void dispose() {
    _disposed = true;
    _rerunQueued = false;
    _debounceTimer?.cancel();
    _debounceTimer = null;
    unawaited(stopRealtime());
  }
}
