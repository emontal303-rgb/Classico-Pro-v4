import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/sync/sync_models.dart';
import 'package:classico_pro/core/sync/sync_outbox_store.dart';
import 'package:classico_pro/core/sync/sync_payload_codec.dart';
import 'package:classico_pro/core/sync/sync_table_catalog.dart';
import 'package:drift/drift.dart';

/// Scans local Drift SQLite tables using indexed timestamp watermarks stored
/// in `cache_meta` and enqueues changed rows into `sync_outbox` in causal order.
///
/// Design highlights:
/// - Covers ALL cloud-mirrored operational, inventory, accounting, HR, and
///   tournament tables without duplicating enqueue calls across 30+ controllers.
/// - Bundles `journal_entries` + their `journal_lines` into atomic
///   `journal_entry_bundle` RPC ops so the server enforces `SUM == 0`.
/// - Skips `users` password/pin columns automatically via `SyncTableCatalog`.
/// - Supports `advanceWatermark` after delta pull to prevent echo re-pushes.
abstract final class SyncOutboxHook {
  static const String _watermarkPrefix = 'sync_hwm:';
  static const int _maxRowsPerTableScan = 200;

  static String _key(String tenantId, String table) =>
      '$_watermarkPrefix$tenantId:$table';

  /// Scans all syncable tables for rows newer than the last local watermark
  /// and enqueues them atomically into `sync_outbox`.
  static Future<int> enqueueDirtyRows({
    required AppDatabase db,
    required SyncOutboxStore outbox,
    required String tenantId,
  }) async {
    int totalEnqueued = 0;

    for (final SyncTableSpec spec in SyncTableCatalog.pullTables) {
      // `journal_lines` are pushed bundled inside `journal_entry_bundle`.
      if (spec.tableName == 'journal_lines') continue;
      if (spec.tableName == 'journal_entries') {
        totalEnqueued += await _enqueueJournalBundles(db, outbox, tenantId, spec);
        continue;
      }

      final String? hwm = await _readWatermark(db, tenantId, spec.tableName);
      final String tsCol = spec.cursorTimestampColumn;
      final String pkCol = spec.primaryKeyColumn;
      final String colsSql = spec.pullColumns.map((String c) => '"$c"').join(', ');

      final List<QueryRow> rows = await db
          .customSelect(
            hwm == null
                ? 'SELECT $colsSql FROM "${spec.tableName}" '
                      'WHERE "tenant_id" = ? '
                      'ORDER BY "$tsCol" ASC, "$pkCol" ASC LIMIT $_maxRowsPerTableScan;'
                : 'SELECT $colsSql FROM "${spec.tableName}" '
                      'WHERE "tenant_id" = ? AND "$tsCol" > ? '
                      'ORDER BY "$tsCol" ASC, "$pkCol" ASC LIMIT $_maxRowsPerTableScan;',
            variables: <Variable<Object>>[
              Variable<String>(tenantId),
              if (hwm != null) Variable<String>(hwm),
            ],
          )
          .get();

      if (rows.isEmpty) continue;

      String? nextHwm = hwm;
      for (final QueryRow row in rows) {
        final String? id = row.data[pkCol]?.toString();
        if (id == null || id.isEmpty) continue;
        final Map<String, dynamic> payload = SyncPayloadCodec.toCloudPayload(
          spec,
          row.data,
        );
        await outbox.enqueue(
          tenantId: tenantId,
          entityType: spec.tableName,
          entityId: id,
          operation: SyncOperation.upsert,
          payload: payload,
        );
        totalEnqueued++;

        final String? rowTs = SyncPayloadCodec.parseUtcTimestamp(
          row.data[tsCol],
        )?.toUtc().toIso8601String();
        if (rowTs != null && (nextHwm == null || rowTs.compareTo(nextHwm) > 0)) {
          nextHwm = rowTs;
        }
      }

      if (nextHwm != null) {
        await _writeWatermark(db, tenantId, spec.tableName, nextHwm);
      }
    }

    return totalEnqueued;
  }

  /// Advances a table's local enqueue watermark after applying remote delta
  /// rows so pulled rows are never echoed straight back to Supabase.
  static Future<void> advanceWatermarkAfterPull({
    required AppDatabase db,
    required String tenantId,
    required String tableName,
    required DateTime pulledMaxUpdatedAtUtc,
  }) async {
    final String incoming = pulledMaxUpdatedAtUtc.toUtc().toIso8601String();
    final String? current = await _readWatermark(db, tenantId, tableName);
    if (current == null || incoming.compareTo(current) > 0) {
      await _writeWatermark(db, tenantId, tableName, incoming);
    }
  }

  static Future<int> _enqueueJournalBundles(
    AppDatabase db,
    SyncOutboxStore outbox,
    String tenantId,
    SyncTableSpec entrySpec,
  ) async {
    final SyncTableSpec? lineSpec = SyncTableCatalog.byName['journal_lines'];
    if (lineSpec == null) return 0;

    final String? hwm = await _readWatermark(db, tenantId, 'journal_entries');
    final String tsCol = entrySpec.cursorTimestampColumn;
    final String entryCols = entrySpec.pullColumns
        .map((String c) => '"$c"')
        .join(', ');
    final String lineCols = lineSpec.pullColumns
        .map((String c) => '"$c"')
        .join(', ');

    final List<QueryRow> entries = await db
        .customSelect(
          hwm == null
              ? 'SELECT $entryCols FROM "journal_entries" '
                    'WHERE "tenant_id" = ? '
                    'ORDER BY "$tsCol" ASC, "id" ASC LIMIT $_maxRowsPerTableScan;'
              : 'SELECT $entryCols FROM "journal_entries" '
                    'WHERE "tenant_id" = ? AND "$tsCol" > ? '
                    'ORDER BY "$tsCol" ASC, "id" ASC LIMIT $_maxRowsPerTableScan;',
          variables: <Variable<Object>>[
            Variable<String>(tenantId),
            if (hwm != null) Variable<String>(hwm),
          ],
        )
        .get();
    if (entries.isEmpty) return 0;

    int count = 0;
    String? nextHwm = hwm;
    for (final QueryRow entryRow in entries) {
      final String? entryId = entryRow.data['id']?.toString();
      if (entryId == null || entryId.isEmpty) continue;
      final List<QueryRow> lines = await db
          .customSelect(
            'SELECT $lineCols FROM "journal_lines" '
            'WHERE "tenant_id" = ? AND "journal_entry_id" = ?;',
            variables: <Variable<Object>>[
              Variable<String>(tenantId),
              Variable<String>(entryId),
            ],
          )
          .get();
      if (lines.length < 2) continue;

      final Map<String, dynamic> bundle = <String, dynamic>{
        'entry': SyncPayloadCodec.toCloudPayload(entrySpec, entryRow.data),
        'lines': lines
            .map(
              (QueryRow l) => SyncPayloadCodec.toCloudPayload(lineSpec, l.data),
            )
            .toList(growable: false),
      };
      await outbox.enqueue(
        tenantId: tenantId,
        entityType: 'journal_entry_bundle',
        entityId: entryId,
        operation: SyncOperation.rpc,
        payload: bundle,
        causalOrderOverride: SyncTableCatalog.causalOrderFor('journal_entries'),
        isAppendOnlyOverride: true,
      );
      count++;

      final String? rowTs = SyncPayloadCodec.parseUtcTimestamp(
        entryRow.data[tsCol],
      )?.toUtc().toIso8601String();
      if (rowTs != null && (nextHwm == null || rowTs.compareTo(nextHwm) > 0)) {
        nextHwm = rowTs;
      }
    }

    if (nextHwm != null) {
      await _writeWatermark(db, tenantId, 'journal_entries', nextHwm);
    }
    return count;
  }

  static Future<String?> _readWatermark(
    AppDatabase db,
    String tenantId,
    String tableName,
  ) async {
    final QueryRow? row = await db
        .customSelect(
          'SELECT "value" FROM "cache_meta" WHERE "key" = ? LIMIT 1;',
          variables: <Variable<Object>>[Variable<String>(_key(tenantId, tableName))],
        )
        .getSingleOrNull();
    return row?.data['value']?.toString();
  }

  static Future<void> _writeWatermark(
    AppDatabase db,
    String tenantId,
    String tableName,
    String isoUtc,
  ) {
    final String nowIso = DateTime.now().toUtc().toIso8601String();
    return db.customStatement(
      'INSERT INTO "cache_meta" ("key", "value", "updated_at") '
      'VALUES (?, ?, ?) '
      'ON CONFLICT("key") DO UPDATE SET '
      '"value" = excluded."value", '
      '"updated_at" = excluded."updated_at";',
      <Object?>[_key(tenantId, tableName), isoUtc, nowIso],
    );
  }
}
