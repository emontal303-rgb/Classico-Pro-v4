import 'dart:async';
import 'dart:convert';

import 'package:classico_pro/core/config/app_config.dart';
import 'package:classico_pro/core/sync/sync_models.dart';
import 'package:classico_pro/core/sync/sync_table_catalog.dart';
import 'package:http/http.dart' as http;

/// Abstract remote transport for batched push RPC & explicit-column delta pull.
abstract interface class SyncRemoteTransport {
  Future<SyncBatchResponse> pushBatch({
    required String accessToken,
    required List<Map<String, dynamic>> ops,
  });

  Future<List<Map<String, dynamic>>> pullDelta({
    required String accessToken,
    required String tenantId,
    required SyncTableSpec spec,
    required DateTime? sinceUpdatedAtUtc,
    required String? sinceRowId,
    int limit = SyncTableCatalog.deltaPageLimit,
  });
}

/// Production PostgREST transport backed by `http.Client`.
///
/// Uses explicit column lists (`?select=...`), cursor tie-breaking on
/// `(cursor_ts, id)`, `limit=200`, `15s` request timeouts, and server-signed
/// device JWTs (never `x-machine-id` or `service_role`!).
class SupabaseHttpSyncTransport implements SyncRemoteTransport {
  SupabaseHttpSyncTransport({http.Client? httpClient})
    : _http = httpClient ?? http.Client(),
      _ownsClient = httpClient == null;

  static const Duration _timeout = Duration(seconds: 15);
  final http.Client _http;
  final bool _ownsClient;

  String _baseUrl() => AppConfig.supabaseUrl.replaceAll(RegExp(r'/+$'), '');

  Map<String, String> _headers(String accessToken) => <String, String>{
    'Content-Type': 'application/json',
    'Accept': 'application/json',
    'apikey': AppConfig.supabaseAnonKey,
    'Authorization': 'Bearer $accessToken',
  };

  @override
  Future<SyncBatchResponse> pushBatch({
    required String accessToken,
    required List<Map<String, dynamic>> ops,
  }) async {
    if (!AppConfig.isCloudConfigured) {
      throw const SyncException(
        statusCode: 0,
        message: 'CLOUD_NOT_CONFIGURED',
        isRetryable: true,
      );
    }
    if (ops.length > SyncTableCatalog.maxBatchSize) {
      throw const SyncException(
        statusCode: 400,
        message: 'Batch exceeds max 50 operations',
        isRetryable: false,
      );
    }

    final Uri uri = Uri.parse('${_baseUrl()}/rest/v1/rpc/rpc_push_sync_batch');
    final http.Response response = await _http
        .post(
          uri,
          headers: _headers(accessToken),
          body: jsonEncode(<String, dynamic>{'p_ops': ops}),
        )
        .timeout(_timeout);

    if (response.statusCode == 401) {
      throw SyncException(
        statusCode: 401,
        message: _extractError(response.body, 'انتهت صلاحية جلسة المزامنة؛ سيتم التجديد تلقائياً.'),
        isAuthRevoked: false,
        isRetryable: true,
      );
    }
    if (response.statusCode == 403) {
      throw SyncException(
        statusCode: 403,
        message: _extractError(response.body, 'تم رفض صلاحية الجهاز من الخادم.'),
        isAuthRevoked: true,
        isRetryable: false,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final bool retryable =
          response.statusCode == 429 || response.statusCode >= 500;
      throw SyncException(
        statusCode: response.statusCode,
        message: _extractError(response.body, 'فشل رفع دفعة المزامنة.'),
        isRetryable: retryable,
      );
    }

    final Object? decoded = jsonDecode(response.body);
    if (decoded is! Map) {
      throw const SyncException(
        statusCode: 500,
        message: 'استجابة غير متوقعة من rpc_push_sync_batch.',
      );
    }
    final List<SyncOpOutcome> outcomes = <SyncOpOutcome>[];
    final Object? rawResults = decoded['results'];
    if (rawResults is List) {
      for (final Object? item in rawResults) {
        if (item is Map) {
          outcomes.add(SyncOpOutcome.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    final DateTime? serverNow = decoded['server_now_utc'] is String
        ? DateTime.tryParse(decoded['server_now_utc'] as String)?.toUtc()
        : null;
    return SyncBatchResponse(outcomes: outcomes, serverNowUtc: serverNow);
  }

  @override
  Future<List<Map<String, dynamic>>> pullDelta({
    required String accessToken,
    required String tenantId,
    required SyncTableSpec spec,
    required DateTime? sinceUpdatedAtUtc,
    required String? sinceRowId,
    int limit = SyncTableCatalog.deltaPageLimit,
  }) async {
    if (!AppConfig.isCloudConfigured) {
      throw const SyncException(statusCode: 0, message: 'CLOUD_NOT_CONFIGURED');
    }
    final int boundedLimit = limit.clamp(1, SyncTableCatalog.deltaPageLimit);
    final String tsCol = spec.cursorTimestampColumn;
    final String pkCol = spec.primaryKeyColumn;

    final Map<String, String> query = <String, String>{
      'select': spec.selectParam,
      'tenant_id': 'eq.$tenantId',
      'order': '$tsCol.asc,$pkCol.asc',
      'limit': '$boundedLimit',
    };

    if (sinceUpdatedAtUtc != null) {
      final String iso = sinceUpdatedAtUtc.toUtc().toIso8601String();
      if (sinceRowId != null && sinceRowId.isNotEmpty) {
        // Tie-safe keyset cursor so rows sharing the exact same timestamp are never skipped!
        query['or'] = '($tsCol.gt.$iso,and($tsCol.eq.$iso,$pkCol.gt.$sinceRowId))';
      } else {
        query[tsCol] = 'gt.$iso';
      }
    }

    final Uri uri = Uri.parse(
      '${_baseUrl()}/rest/v1/${spec.tableName}',
    ).replace(queryParameters: query);

    final http.Response response = await _http
        .get(uri, headers: _headers(accessToken))
        .timeout(_timeout);

    if (response.statusCode == 401) {
      throw SyncException(
        statusCode: 401,
        message: _extractError(response.body, 'انتهت صلاحية جلسة المزامنة؛ سيتم التجديد تلقائياً.'),
        isAuthRevoked: false,
        isRetryable: true,
      );
    }
    if (response.statusCode == 403) {
      throw SyncException(
        statusCode: 403,
        message: _extractError(response.body, 'تم سحب صلاحية الجهاز.'),
        isAuthRevoked: true,
        isRetryable: false,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw SyncException(
        statusCode: response.statusCode,
        message: _extractError(response.body, 'فشل سحب تحديثات ${spec.tableName}.'),
        isRetryable: response.statusCode == 429 || response.statusCode >= 500,
      );
    }

    final Object? decoded = jsonDecode(response.body);
    if (decoded is! List) return const <Map<String, dynamic>>[];
    return decoded
        .whereType<Map<dynamic, dynamic>>()
        .map((Map<dynamic, dynamic> row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  String _extractError(String body, String fallback) {
    if (body.trim().isEmpty) return fallback;
    try {
      final Object? parsed = jsonDecode(body);
      if (parsed is Map) {
        final String? msg =
            (parsed['message'] ?? parsed['error'] ?? parsed['hint'])?.toString();
        if (msg != null && msg.trim().isNotEmpty) return msg;
      }
    } on FormatException {
      return fallback;
    }
    return fallback;
  }

  void dispose() {
    if (_ownsClient) {
      _http.close();
    }
  }
}
