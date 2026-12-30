import 'dart:convert';

import 'package:classico_pro/core/accounting/scaled_qty.dart';
import 'package:classico_pro/core/sync/sync_table_catalog.dart';

/// Bidirectional codec between Drift SQLite rows and Supabase PostgREST JSON.
///
/// Handles:
/// - `ScaledQty` (`int ×10,000`) <-> `NUMERIC(14,4)` 4-decimal strings (`'5000.0000'`).
/// - SQLite `0`/`1` booleans <-> JSON `false`/`true`.
/// - SQLite epoch seconds/ms <-> ISO-8601 UTC strings.
/// - JSON text columns <-> native JSON objects/arrays.
/// - Strict column allowlisting (prevents unknown/secret field leakage).
abstract final class SyncPayloadCodec {
  /// Encodes a local Drift row map into a Supabase JSON payload ready for push.
  static Map<String, dynamic> toCloudPayload(
    SyncTableSpec spec,
    Map<String, Object?> localRow,
  ) {
    final Map<String, dynamic> out = <String, dynamic>{};
    for (final String col in spec.pullColumns) {
      if (!localRow.containsKey(col)) continue;
      final Object? raw = localRow[col];
      out[col] = _encodeField(spec, col, raw);
    }
    return out;
  }

  /// Decodes a Supabase JSON row into SQLite column values ready for upsert.
  static Map<String, Object?> toLocalRow(
    SyncTableSpec spec,
    Map<String, dynamic> cloudRow,
  ) {
    final Map<String, Object?> out = <String, Object?>{};
    for (final String col in spec.pullColumns) {
      if (!cloudRow.containsKey(col)) continue;
      final Object? raw = cloudRow[col];
      out[col] = _decodeField(spec, col, raw);
    }
    return out;
  }

  /// Converts a raw Supabase ISO-8601 timestamp or DateTime to UTC `DateTime`.
  static DateTime? parseUtcTimestamp(Object? value) {
    if (value == null) return null;
    if (value is DateTime) return value.toUtc();
    if (value is int) {
      // Drift SQLite default stores Unix seconds unless value exceeds 1e11 (ms).
      final int ms = value.abs() > 100000000000 ? value : value * 1000;
      return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    }
    if (value is String && value.trim().isNotEmpty) {
      return DateTime.tryParse(value.trim())?.toUtc();
    }
    return null;
  }

  /// Converts a local or cloud `ScaledQty` value to a 4-decimal string.
  static String encodeScaledQty(Object? raw) {
    if (raw is int) return ScaledQty.fromScaled(raw).toDecimal4();
    if (raw is ScaledQty) return raw.toDecimal4();
    if (raw is String) return ScaledQty.parse(raw).toDecimal4();
    if (raw is num) return ScaledQty.parse(raw.toString()).toDecimal4();
    return ScaledQty.zero.toDecimal4();
  }

  /// Parses a cloud `NUMERIC(14,4)` string/num into an integer scaled `×10,000`.
  static int decodeScaledQty(Object? raw) {
    if (raw == null) return 0;
    if (raw is int) return ScaledQty.fromInt(raw).scaled;
    if (raw is String) return ScaledQty.parse(raw).scaled;
    if (raw is num) return ScaledQty.parse(raw.toString()).scaled;
    return 0;
  }

  static Object? _encodeField(SyncTableSpec spec, String col, Object? raw) {
    if (raw == null) return null;
    if (spec.scaledQtyColumns.contains(col)) {
      return encodeScaledQty(raw);
    }
    if (spec.boolColumns.contains(col)) {
      return raw == true || raw == 1;
    }
    if (spec.timestampColumns.contains(col)) {
      return parseUtcTimestamp(raw)?.toUtc().toIso8601String();
    }
    if (spec.jsonColumns.contains(col)) {
      if (raw is String) {
        final String trimmed = raw.trim();
        if (trimmed.isEmpty) return null;
        try {
          return jsonDecode(trimmed);
        } on FormatException {
          return trimmed;
        }
      }
      return raw;
    }
    return raw;
  }

  static Object? _decodeField(SyncTableSpec spec, String col, Object? raw) {
    if (raw == null) return null;
    if (spec.scaledQtyColumns.contains(col)) {
      return decodeScaledQty(raw);
    }
    if (spec.boolColumns.contains(col)) {
      return (raw == true || raw == 1) ? 1 : 0;
    }
    if (spec.timestampColumns.contains(col)) {
      final DateTime? dt = parseUtcTimestamp(raw);
      // Matches `build.yaml`: `store_date_time_values_as_text: true`!
      return dt?.toUtc().toIso8601String();
    }
    if (spec.jsonColumns.contains(col)) {
      if (raw is String) return raw;
      return jsonEncode(raw);
    }
    return raw;
  }
}
