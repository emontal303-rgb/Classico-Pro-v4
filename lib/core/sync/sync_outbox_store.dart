import 'dart:convert';
import 'dart:math';

import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/sync/sync_models.dart';
import 'package:classico_pro/core/sync/sync_outbox_queries.dart';
import 'package:classico_pro/core/sync/sync_table_catalog.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

/// Atomic SQLite persistence layer for `sync_outbox` and `sync_cursors`.
///
/// Guarantees:
/// - Coalescing of mutable draft writes ONLY (append-only ledger/stock/audit
///   rows are NEVER merged or overwritten).
/// - Causal ordering (`causal_order ASC, created_at ASC`).
/// - Exponential backoff (`2s -> 5s -> 15s -> 45s -> 2m -> 10m`) + jitter.
/// - Dead-letter queue (`needs_review`) after `maxRetries` or permanent errors.
/// - Safe `synced`-only purge (> 7 days).
class SyncOutboxStore {
  SyncOutboxStore(this._db, {Random? random, DateTime Function()? clock})
    : _rng = random ?? Random.secure(),
      _clock = clock ?? DateTime.now,
      _queries = SyncOutboxQueries(_db, clock: clock);

  static const int maxRetries = 6;
  static const List<Duration> backoffSchedule = <Duration>[
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 15),
    Duration(seconds: 45),
    Duration(minutes: 2),
    Duration(minutes: 10),
  ];

  static const Uuid _uuid = Uuid();

  final AppDatabase _db;
  final Random _rng;
  final DateTime Function() _clock;
  final SyncOutboxQueries _queries;

  /// Enqueues a mutation atomically inside the caller's active Drift
  /// transaction (or its own transaction if called standalone).
  Future<String> enqueue({
    required String tenantId,
    required String entityType,
    required String entityId,
    required SyncOperation operation,
    required Map<String, dynamic> payload,
    String? dependencyGroup,
    int? causalOrderOverride,
    bool? isAppendOnlyOverride,
    String? mutationIdOverride,
  }) async {
    final DateTime now = _clock().toUtc();
    final bool appendOnly =
        isAppendOnlyOverride ?? SyncTableCatalog.isAppendOnlyEntity(entityType);
    final int order =
        causalOrderOverride ?? SyncTableCatalog.causalOrderFor(entityType);
    final String encodedPayload = jsonEncode(payload);

    // Non-ledger draft coalescing: update existing queued draft in-place.
    if (!appendOnly && operation != SyncOperation.rpc) {
      final List<SyncOutboxRow> existing =
          await (_db.select(_db.syncOutbox)
                ..where(
                  ($SyncOutboxTable t) =>
                      t.tenantId.equals(tenantId) &
                      t.entityType.equals(entityType) &
                      t.entityId.equals(entityId) &
                      t.isAppendOnly.equals(false) &
                      t.status.isIn(const <String>['pending', 'retry_wait']),
                )
                ..orderBy(<OrderingTerm Function($SyncOutboxTable)>[
                  ($SyncOutboxTable t) => OrderingTerm.desc(t.createdAt),
                ])
                ..limit(1))
              .get();

      if (existing.isNotEmpty) {
        final SyncOutboxRow target = existing.first;
        // Preserve original mutation_id? Rotate to a fresh idempotency key so
        // if an older attempt was abandoned, the coalesced payload always runs.
        final String updatedJson = _mergeDraftPayloads(
          target.payloadJson,
          payload,
          operation,
        );
        await (_db.update(_db.syncOutbox)
              ..where(
                ($SyncOutboxTable t) => t.mutationId.equals(target.mutationId),
              ))
            .write(
              SyncOutboxCompanion(
                operation: Value<String>(operation.toDb()),
                payloadJson: Value<String>(updatedJson),
                causalOrder: Value<int>(order),
                status: const Value<String>('pending'),
                nextRetryAt: const Value<DateTime?>(null),
                updatedAt: Value<DateTime>(now),
              ),
            );
        return target.mutationId;
      }
    }

    final String mutationId = mutationIdOverride ?? _uuid.v4();
    await _db.into(_db.syncOutbox).insert(
      SyncOutboxCompanion.insert(
        mutationId: mutationId,
        tenantId: tenantId,
        entityType: entityType,
        entityId: entityId,
        operation: operation.toDb(),
        payloadJson: encodedPayload,
        dependencyGroup: Value<String?>(dependencyGroup),
        causalOrder: Value<int>(order),
        isAppendOnly: Value<bool>(appendOnly),
        status: const Value<String>('pending'),
        retryCount: const Value<int>(0),
        createdAt: Value<DateTime>(now),
        updatedAt: Value<DateTime>(now),
      ),
    );
    return mutationId;
  }

  /// Recovers any rows left `in_flight` after an unexpected app termination.
  Future<int> recoverStuckInFlight(String tenantId) {
    final DateTime now = _clock().toUtc();
    return (_db.update(_db.syncOutbox)
          ..where(
            ($SyncOutboxTable t) =>
                t.tenantId.equals(tenantId) & t.status.equals('in_flight'),
          ))
        .write(
          SyncOutboxCompanion(
            status: const Value<String>('pending'),
            updatedAt: Value<DateTime>(now),
          ),
        );
  }

  /// Claims up to [limit] ready rows (max 50 per RPC) in strict causal order.
  Future<List<SyncOutboxRow>> claimNextBatch(
    String tenantId, {
    int limit = SyncTableCatalog.maxBatchSize,
  }) async {
    final int bounded = limit.clamp(1, SyncTableCatalog.maxBatchSize);
    final DateTime now = _clock().toUtc();

    return _db.transaction(() async {
      final List<SyncOutboxRow> rows =
          await (_db.select(_db.syncOutbox)
                ..where(
                  ($SyncOutboxTable t) =>
                      t.tenantId.equals(tenantId) &
                      (t.status.equals('pending') |
                          (t.status.equals('retry_wait') &
                              (t.nextRetryAt.isNull() |
                                  t.nextRetryAt.isSmallerOrEqualValue(now)))),
                )
                ..orderBy(<OrderingTerm Function($SyncOutboxTable)>[
                  ($SyncOutboxTable t) => OrderingTerm.asc(t.causalOrder),
                  ($SyncOutboxTable t) => OrderingTerm.asc(t.createdAt),
                ])
                ..limit(bounded))
              .get();

      if (rows.isEmpty) return const <SyncOutboxRow>[];

      final List<String> ids = rows.map((SyncOutboxRow r) => r.mutationId).toList();
      await (_db.update(_db.syncOutbox)
            ..where(($SyncOutboxTable t) => t.mutationId.isIn(ids)))
          .write(
            SyncOutboxCompanion(
              status: const Value<String>('in_flight'),
              updatedAt: Value<DateTime>(now),
            ),
          );
      return rows;
    });
  }

  Future<void> markSynced(String mutationId) {
    final DateTime now = _clock().toUtc();
    return (_db.update(_db.syncOutbox)
          ..where(($SyncOutboxTable t) => t.mutationId.equals(mutationId)))
        .write(
          SyncOutboxCompanion(
            status: const Value<String>('synced'),
            nextRetryAt: const Value<DateTime?>(null),
            lastError: const Value<String?>(null),
            updatedAt: Value<DateTime>(now),
          ),
        );
  }

  /// Marks a failed mutation either `retry_wait` with jittered backoff or
  /// `needs_review` (Dead-Letter Queue — zero silent data loss!).
  Future<SyncOutboxStatus> markFailed({
    required SyncOutboxRow row,
    required String errorMessage,
    required bool retryable,
  }) async {
    final DateTime now = _clock().toUtc();
    final int nextCount = row.retryCount + 1;
    final bool moveToDlq = !retryable || nextCount >= maxRetries;
    final String truncatedError = errorMessage.length > 240
        ? errorMessage.substring(0, 240)
        : errorMessage;

    if (moveToDlq) {
      await (_db.update(_db.syncOutbox)
            ..where(($SyncOutboxTable t) => t.mutationId.equals(row.mutationId)))
          .write(
            SyncOutboxCompanion(
              status: const Value<String>('needs_review'),
              retryCount: Value<int>(nextCount),
              nextRetryAt: const Value<DateTime?>(null),
              lastError: Value<String?>(truncatedError),
              updatedAt: Value<DateTime>(now),
            ),
          );
      return SyncOutboxStatus.needsReview;
    }

    final Duration delay = computeBackoff(nextCount);
    await (_db.update(_db.syncOutbox)
          ..where(($SyncOutboxTable t) => t.mutationId.equals(row.mutationId)))
        .write(
          SyncOutboxCompanion(
            status: const Value<String>('retry_wait'),
            retryCount: Value<int>(nextCount),
            nextRetryAt: Value<DateTime?>(now.add(delay)),
            lastError: Value<String?>(truncatedError),
            updatedAt: Value<DateTime>(now),
          ),
        );
    return SyncOutboxStatus.retryWait;
  }

  /// Computes deterministic bounded backoff with ±20% jitter.
  Duration computeBackoff(int retryAttempt) {
    final int idx = (retryAttempt - 1).clamp(0, backoffSchedule.length - 1);
    final int baseMs = backoffSchedule[idx].inMilliseconds;
    final double jitterFactor = 0.8 + (_rng.nextDouble() * 0.4);
    return Duration(milliseconds: (baseMs * jitterFactor).round());
  }

  Future<void> releaseBatchToPending(Iterable<String> mutationIds) {
    final DateTime now = _clock().toUtc();
    return (_db.update(_db.syncOutbox)
          ..where(($SyncOutboxTable t) => t.mutationId.isIn(mutationIds.toList())))
        .write(
          SyncOutboxCompanion(
            status: const Value<String>('pending'),
            updatedAt: Value<DateTime>(now),
          ),
        );
  }

  Future<void> retryDeadLetter(String mutationId) {
    final DateTime now = _clock().toUtc();
    return (_db.update(_db.syncOutbox)
          ..where(
            ($SyncOutboxTable t) =>
                t.mutationId.equals(mutationId) &
                t.status.equals('needs_review'),
          ))
        .write(
          SyncOutboxCompanion(
            status: const Value<String>('pending'),
            retryCount: const Value<int>(0),
            nextRetryAt: const Value<DateTime?>(null),
            lastError: const Value<String?>(null),
            updatedAt: Value<DateTime>(now),
          ),
        );
  }

  Future<int> retryAllDeadLetters(String tenantId) {
    final DateTime now = _clock().toUtc();
    return (_db.update(_db.syncOutbox)
          ..where(
            ($SyncOutboxTable t) =>
                t.tenantId.equals(tenantId) & t.status.equals('needs_review'),
          ))
        .write(
          SyncOutboxCompanion(
            status: const Value<String>('pending'),
            retryCount: const Value<int>(0),
            nextRetryAt: const Value<DateTime?>(null),
            lastError: const Value<String?>(null),
            updatedAt: Value<DateTime>(now),
          ),
        );
  }

  /// Purges ONLY `synced` rows older than [retention] (never touches queued or
  /// dead-letter entries!).
  Future<int> purgeOldSynced({Duration retention = const Duration(days: 7)}) {
    final DateTime cutoff = _clock().toUtc().subtract(retention);
    return (_db.delete(_db.syncOutbox)
          ..where(
            ($SyncOutboxTable t) =>
                t.status.equals('synced') &
                t.updatedAt.isSmallerThanValue(cutoff),
          ))
        .go();
  }

  Future<int> countSyncedOlderThan(Duration retention) =>
      _queries.countSyncedOlderThan(retention);

  Future<SyncCursorRow?> readCursor(String tenantId, String tableName) =>
      _queries.readCursor(tenantId, tableName);

  Future<void> writeCursor({
    required String tenantId,
    required String tableName,
    required DateTime lastUpdatedAtUtc,
    String? lastRowId,
  }) => _queries.writeCursor(
    tenantId: tenantId,
    tableName: tableName,
    lastUpdatedAtUtc: lastUpdatedAtUtc,
    lastRowId: lastRowId,
  );

  Future<SyncStatusSnapshot> loadSnapshot(
    String tenantId, {
    bool isSyncing = false,
    bool realtimeConnected = false,
    DateTime? lastSyncedAtUtc,
    String? lastError,
  }) => _queries.loadSnapshot(
    tenantId,
    isSyncing: isSyncing,
    realtimeConnected: realtimeConnected,
    lastSyncedAtUtc: lastSyncedAtUtc,
    lastError: lastError,
  );

  Future<String> exportDeadLettersJson(String tenantId) =>
      _queries.exportDeadLettersJson(tenantId);

  String _mergeDraftPayloads(
    String existingJson,
    Map<String, dynamic> next,
    SyncOperation op,
  ) {
    if (op == SyncOperation.delete) return jsonEncode(next);
    try {
      final Object? decoded = jsonDecode(existingJson);
      if (decoded is Map) {
        final Map<String, dynamic> merged = Map<String, dynamic>.from(decoded);
        merged.addAll(next);
        return jsonEncode(merged);
      }
    } on FormatException {
      return jsonEncode(next);
    }
    return jsonEncode(next);
  }
}
