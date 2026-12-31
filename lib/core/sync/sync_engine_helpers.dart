import 'dart:convert';

import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/sync/sync_delta_applier.dart';
import 'package:classico_pro/core/sync/sync_outbox_hook.dart';
import 'package:classico_pro/core/sync/sync_outbox_store.dart';
import 'package:classico_pro/core/sync/sync_remote_transport.dart';
import 'package:classico_pro/core/sync/sync_table_catalog.dart';

/// Stateless helper functions extracted from `SyncQueueEngine` to keep the
/// coordinator well under the 400-line ceiling.
abstract final class SyncEngineHelpers {
  static Map<String, dynamic> decodeJsonObject(String raw) {
    try {
      final Object? parsed = jsonDecode(raw);
      if (parsed is Map) return Map<String, dynamic>.from(parsed);
    } on FormatException {
      return <String, dynamic>{};
    }
    return <String, dynamic>{};
  }

  static Future<int> pullTableDeltas({
    required AppDatabase db,
    required SyncOutboxStore outbox,
    required SyncRemoteTransport remote,
    required SyncDeltaApplier applier,
    required String tenantId,
    required String accessToken,
    required SyncTableSpec spec,
    required bool enableAutoEnqueue,
  }) async {
    int total = 0;
    for (int page = 0; page < SyncTableCatalog.maxPagesPerTablePerCycle; page++) {
      final SyncCursorRow? cursor = await outbox.readCursor(
        tenantId,
        spec.tableName,
      );
      final List<Map<String, dynamic>> rows = await remote.pullDelta(
        accessToken: accessToken,
        tenantId: tenantId,
        spec: spec,
        sinceUpdatedAtUtc: cursor?.lastUpdatedAt,
        sinceRowId: cursor?.lastRowId,
        limit: SyncTableCatalog.deltaPageLimit,
      );
      if (rows.isEmpty) break;
      final ({int applied, int rejectedCrossTenant}) result = await applier
          .applyPage(expectedTenantId: tenantId, spec: spec, rows: rows);
      total += result.applied;
      if (enableAutoEnqueue && result.applied > 0) {
        final SyncCursorRow? updatedCursor = await outbox.readCursor(
          tenantId,
          spec.tableName,
        );
        if (updatedCursor != null) {
          await SyncOutboxHook.advanceWatermarkAfterPull(
            db: db,
            tenantId: tenantId,
            tableName: spec.tableName,
            pulledMaxUpdatedAtUtc: updatedCursor.lastUpdatedAt,
          );
        }
      }
      if (rows.length < SyncTableCatalog.deltaPageLimit) break;
    }
    return total;
  }
}
