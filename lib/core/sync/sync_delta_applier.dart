import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/sync/sync_outbox_store.dart';
import 'package:classico_pro/core/sync/sync_payload_codec.dart';
import 'package:classico_pro/core/sync/sync_table_catalog.dart';
import 'package:drift/drift.dart';

/// Applies pulled Supabase delta rows into local Drift SQLite inside atomic
/// transactions while enforcing:
/// 1. Defense-in-depth `tenant_id` check (drops/counts any cross-tree row!).
/// 2. Append-only safety (`INSERT OR IGNORE` so immutability triggers never fail).
/// 3. Field-level optimistic `version` merge for mutable `sessions` and
///    `lounge_invoices` (never clobbers a newer local open draft or reopens a
///    locally closed invoice!).
/// 4. Safe placeholder `password_hash` for remotely pulled `users` rows
///    (since `password_hash` is revoked on `SELECT` in Postgres `0004`).
/// 5. Atomic `(last_updated_at, last_row_id)` cursor advancement.
class SyncDeltaApplier {
  SyncDeltaApplier(this._db, this._outbox);

  static const String remoteUserSentinelHash = '!cloud_remote_no_local_password!';
  static const Set<String> _closedStates = <String>{
    'closed',
    'transferred',
    'voided',
  };

  final AppDatabase _db;
  final SyncOutboxStore _outbox;

  /// Returns `(appliedCount, rejectedCrossTenantCount)`.
  Future<({int applied, int rejectedCrossTenant})> applyPage({
    required String expectedTenantId,
    required SyncTableSpec spec,
    required List<Map<String, dynamic>> rows,
  }) async {
    if (rows.isEmpty) return (applied: 0, rejectedCrossTenant: 0);

    int applied = 0;
    int rejected = 0;
    DateTime? maxTs;
    String? maxRowId;

    await _db.transaction(() async {
      for (final Map<String, dynamic> rawRow in rows) {
        final String? rowTenant = rawRow['tenant_id']?.toString().trim();
        if (rowTenant != expectedTenantId) {
          rejected++;
          continue;
        }

        final String? rowId = rawRow[spec.primaryKeyColumn]?.toString();
        final DateTime? rowTs = SyncPayloadCodec.parseUtcTimestamp(
          rawRow[spec.cursorTimestampColumn],
        );

        final Map<String, Object?> localMap = SyncPayloadCodec.toLocalRow(
          spec,
          rawRow,
        );
        if (localMap.isEmpty) continue;

        final bool written = await _upsertRow(spec, localMap);
        if (written) {
          applied++;
        }

        if (rowTs != null &&
            (maxTs == null ||
                rowTs.isAfter(maxTs!) ||
                (rowTs.isAtSameMomentAs(maxTs!) &&
                    (rowId ?? '').compareTo(maxRowId ?? '') > 0))) {
          maxTs = rowTs;
          maxRowId = rowId;
        }
      }

      if (maxTs != null) {
        await _outbox.writeCursor(
          tenantId: expectedTenantId,
          tableName: spec.tableName,
          lastUpdatedAtUtc: maxTs!,
          lastRowId: maxRowId,
        );
      }
    });

    return (applied: applied, rejectedCrossTenant: rejected);
  }

  Future<bool> _upsertRow(
    SyncTableSpec spec,
    Map<String, Object?> localMap,
  ) async {
    final String table = spec.tableName;
    final String pk = spec.primaryKeyColumn;
    final Object? idVal = localMap[pk];
    if (idVal == null) return false;

    if (spec.isAppendOnly) {
      final List<String> cols = localMap.keys.toList(growable: false);
      final String colSql = cols.map((String c) => '"$c"').join(', ');
      final String placeholders = List<String>.filled(cols.length, '?').join(', ');
      final List<Object?> args =
          cols.map((String c) => localMap[c]).toList(growable: false);
      await _db.customStatement(
        'INSERT OR IGNORE INTO "$table" ($colSql) VALUES ($placeholders);',
        args,
      );
      return true;
    }

    // Check existing row for version-aware merge on `sessions`/`lounge_invoices`
    // and to preserve local `password_hash` on `users`.
    final QueryRow? existing = await _db
        .customSelect(
          'SELECT * FROM "$table" WHERE "$pk" = ? LIMIT 1;',
          variables: <Variable<Object>>[_toVariable(idVal)],
        )
        .getSingleOrNull();

    if (existing != null && spec.supportsFieldMerge) {
      final int localVersion = (existing.data['version'] as int?) ?? 1;
      final int remoteVersion = (localMap['version'] as int?) ?? 1;
      final String localStatus = existing.data['status']?.toString() ?? '';
      final String remoteStatus = localMap['status']?.toString() ?? '';

      // Never reopen a locally closed/transferred/voided invoice from stale data.
      if (_closedStates.contains(localStatus) &&
          !_closedStates.contains(remoteStatus)) {
        return false;
      }

      // If local draft is strictly newer, keep local financial/state fields
      // and merge non-conflicting metadata (`notes`) if remote provided one.
      if (localVersion > remoteVersion) {
        final String? remoteNotes = localMap['notes']?.toString();
        final String? localNotes = existing.data['notes']?.toString();
        if (remoteNotes != null &&
            remoteNotes.isNotEmpty &&
            (localNotes == null || localNotes.isEmpty)) {
          await _db.customStatement(
            'UPDATE "$table" SET "notes" = ? WHERE "$pk" = ?;',
            <Object?>[remoteNotes, idVal],
          );
          return true;
        }
        return false;
      }
    }

    final Map<String, Object?> toWrite = Map<String, Object?>.from(localMap);
    if (table == 'users') {
      if (existing == null) {
        toWrite['password_hash'] ??= remoteUserSentinelHash;
      } else {
        toWrite.remove('password_hash');
        toWrite.remove('pin_hash');
      }
    }

    final List<String> cols = toWrite.keys.toList(growable: false);
    final String colSql = cols.map((String c) => '"$c"').join(', ');
    final String placeholders = List<String>.filled(cols.length, '?').join(', ');
    final List<Object?> args = cols.map((String c) => toWrite[c]).toList(growable: false);

    if (existing == null) {
      await _db.customStatement(
        'INSERT INTO "$table" ($colSql) VALUES ($placeholders);',
        args,
      );
      return true;
    }

    final List<String> updateCols = cols.where((String c) => c != pk).toList(growable: false);
    if (updateCols.isEmpty) return false;
    final String setSql = updateCols.map((String c) => '"$c" = ?').join(', ');
    final List<Object?> updateArgs = <Object?>[
      for (final String c in updateCols) toWrite[c],
      idVal,
    ];
    await _db.customStatement(
      'UPDATE "$table" SET $setSql WHERE "$pk" = ?;',
      updateArgs,
    );
    return true;
  }

  Variable<Object> _toVariable(Object? value) {
    if (value == null) return const Variable<String>('');
    if (value is int) return Variable<int>(value);
    if (value is double) return Variable<double>(value);
    if (value is bool) return Variable<bool>(value);
    return Variable<String>(value.toString());
  }
}
