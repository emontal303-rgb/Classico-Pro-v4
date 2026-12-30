import 'dart:convert';

import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/sync/sync_models.dart';
import 'package:drift/drift.dart';

/// Read/cursor/dead-letter query helpers extracted from `SyncOutboxStore`
/// to keep every source module compact and maintainable (`<= 350` lines).
class SyncOutboxQueries {
  SyncOutboxQueries(this._db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final DateTime Function() _clock;

  Future<int> countSyncedOlderThan(Duration retention) async {
    final DateTime cutoff = _clock().toUtc().subtract(retention);
    final Expression<int> countExpr = _db.syncOutbox.mutationId.count();
    final JoinedSelectStatement<HasResultSet, dynamic> q =
        _db.selectOnly(_db.syncOutbox)
          ..addColumns(<Expression<Object>>[countExpr])
          ..where(
            _db.syncOutbox.status.equals('synced') &
                _db.syncOutbox.updatedAt.isSmallerThanValue(cutoff),
          );
    return (await q.getSingle()).read(countExpr) ?? 0;
  }

  Future<SyncCursorRow?> readCursor(String tenantId, String tableName) {
    return (_db.select(_db.syncCursors)..where(
          ($SyncCursorsTable t) =>
              t.tenantId.equals(tenantId) & t.tableNameKey.equals(tableName),
        ))
        .getSingleOrNull();
  }

  Future<void> writeCursor({
    required String tenantId,
    required String tableName,
    required DateTime lastUpdatedAtUtc,
    String? lastRowId,
  }) {
    return _db
        .into(_db.syncCursors)
        .insertOnConflictUpdate(
          SyncCursorsCompanion.insert(
            tenantId: tenantId,
            tableNameKey: tableName,
            lastUpdatedAt: lastUpdatedAtUtc.toUtc(),
            lastRowId: Value<String?>(lastRowId),
            syncedAt: Value<DateTime>(_clock().toUtc()),
          ),
        );
  }

  Future<SyncStatusSnapshot> loadSnapshot(
    String tenantId, {
    bool isSyncing = false,
    bool realtimeConnected = false,
    DateTime? lastSyncedAtUtc,
    String? lastError,
  }) async {
    final List<SyncOutboxRow> rows = await (_db.select(_db.syncOutbox)
          ..where(
            ($SyncOutboxTable t) =>
                t.tenantId.equals(tenantId) & t.status.isNotValue('synced'),
          ))
        .get();

    int pending = 0;
    int retryWait = 0;
    final List<SyncDeadLetterItem> dlq = <SyncDeadLetterItem>[];

    for (final SyncOutboxRow r in rows) {
      switch (r.status) {
        case 'pending':
        case 'in_flight':
          pending++;
        case 'retry_wait':
          retryWait++;
        case 'needs_review':
          dlq.add(
            SyncDeadLetterItem(
              mutationId: r.mutationId,
              entityType: r.entityType,
              entityId: r.entityId,
              operation: r.operation,
              retryCount: r.retryCount,
              lastError: r.lastError ?? 'خطأ غير معروف',
              payloadJson: r.payloadJson,
              createdAtUtc: r.createdAt.toUtc(),
            ),
          );
      }
    }

    return SyncStatusSnapshot(
      pendingCount: pending,
      retryWaitCount: retryWait,
      needsReviewCount: dlq.length,
      isSyncing: isSyncing,
      realtimeConnected: realtimeConnected,
      lastSyncedAtUtc: lastSyncedAtUtc,
      lastError: lastError,
      deadLetterItems: dlq,
    );
  }

  Future<String> exportDeadLettersJson(String tenantId) async {
    final SyncStatusSnapshot snap = await loadSnapshot(tenantId);
    return const JsonEncoder.withIndent('  ').convert(<String, dynamic>{
      'exported_at_utc': _clock().toUtc().toIso8601String(),
      'tenant_id': tenantId,
      'count': snap.deadLetterItems.length,
      'items': snap.deadLetterItems
          .map((SyncDeadLetterItem i) => i.toJson())
          .toList(growable: false),
    });
  }
}
