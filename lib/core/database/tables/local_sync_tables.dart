import 'package:drift/drift.dart';

/// Local-only transactional sync outbox (never mirrored to Supabase directly).
/// Used by Sprint 4 `SyncQueueEngine`.
@DataClassName('SyncOutboxRow')
@TableIndex.sql('''
  CREATE INDEX idx_sync_outbox_dispatch
    ON sync_outbox (status, causal_order, created_at);
''')
@TableIndex.sql('''
  CREATE INDEX idx_sync_outbox_coalesce
    ON sync_outbox (tenant_id, entity_type, entity_id, status)
    WHERE is_append_only = 0;
''')
class SyncOutbox extends Table {
  TextColumn get mutationId => text()();
  TextColumn get tenantId => text()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get operation => text().customConstraint(
    "NOT NULL CHECK (operation IN ('upsert', 'delete', 'rpc'))",
  )();
  TextColumn get payloadJson => text()();
  TextColumn get dependencyGroup => text().nullable()();
  IntColumn get causalOrder => integer().withDefault(const Constant(100))();
  BoolColumn get isAppendOnly => boolean().withDefault(const Constant(false))();
  TextColumn get status => text().customConstraint(
    "NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'in_flight', 'synced', 'retry_wait', 'needs_review'))",
  )();
  IntColumn get retryCount => integer().withDefault(const Constant(0))();
  DateTimeColumn get nextRetryAt => dateTime().nullable()();
  TextColumn get lastError => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{mutationId};
}

/// Local-only delta pull cursors per table (used by Sprint 4 `SyncQueueEngine`).
@DataClassName('SyncCursorRow')
class SyncCursors extends Table {
  TextColumn get tenantId => text()();
  TextColumn get tableNameKey => text()();
  DateTimeColumn get lastUpdatedAt => dateTime()();
  TextColumn get lastRowId => text().nullable()();
  DateTimeColumn get syncedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{tenantId, tableNameKey};
}

/// Local-only cache metadata & content hashes (used by Sprint 4 backup/cleaner).
@DataClassName('CacheMetaRow')
class CacheMeta extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  TextColumn get contentHash => text().nullable()();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{key};
}
