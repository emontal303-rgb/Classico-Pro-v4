import 'dart:convert';
import 'dart:typed_data';

import 'package:classico_pro/core/backup/backup_models.dart';
import 'package:classico_pro/core/config/app_config.dart';
import 'package:http/http.dart' as http;

/// Abstract private cloud storage gateway for compressed `.cbk.gz` backups.
/// Enforces tenant path isolation `tenants/<tenant_id>/<tier>/<filename>`.
abstract interface class CloudBackupStorage {
  Future<void> uploadBackup({
    required String accessToken,
    required String objectKey,
    required Uint8List bytes,
  });

  Future<Uint8List> downloadBackup({
    required String accessToken,
    required String objectKey,
  });

  Future<List<CloudBackupObject>> listBackups({
    required String accessToken,
    required String tenantId,
    required BackupTier tier,
  });

  Future<void> removeBackups({
    required String accessToken,
    required List<String> objectKeys,
  });
}

/// Production Supabase Storage implementation targeting the private
/// `tenant-backups` bucket (`tenants/<tenant_id>/...`).
class SupabaseHttpBackupStorage implements CloudBackupStorage {
  SupabaseHttpBackupStorage({http.Client? httpClient})
    : _http = httpClient ?? http.Client(),
      _ownsClient = httpClient == null;

  static const String bucketId = 'tenant-backups';
  static const Duration _timeout = Duration(seconds: 30);

  final http.Client _http;
  final bool _ownsClient;

  String _baseUrl() => AppConfig.supabaseUrl.replaceAll(RegExp(r'/+$'), '');

  Map<String, String> _headers(String accessToken, {String? contentType}) =>
      <String, String>{
        'apikey': AppConfig.supabaseAnonKey,
        'Authorization': 'Bearer $accessToken',
        'Content-Type': ?contentType,
      };

  @override
  Future<void> uploadBackup({
    required String accessToken,
    required String objectKey,
    required Uint8List bytes,
  }) async {
    if (!AppConfig.isCloudConfigured) {
      throw const BackupException('CLOUD_DISABLED', 'السحابة غير مهيأة حالياً.');
    }
    _assertTenantKey(objectKey);
    final Uri uri = Uri.parse(
      '${_baseUrl()}/storage/v1/object/$bucketId/$objectKey',
    );
    final http.Response response = await _http
        .post(
          uri,
          headers: <String, String>{
            ..._headers(accessToken, contentType: 'application/gzip'),
            'x-upsert': 'true',
          },
          body: bytes,
        )
        .timeout(_timeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw BackupException(
        'CLOUD_UPLOAD_FAILED',
        'فشل رفع النسخة الاحتياطية (${response.statusCode})${_extractErrorDetail(response.body)}.',
      );
    }
  }

  @override
  Future<Uint8List> downloadBackup({
    required String accessToken,
    required String objectKey,
  }) async {
    _assertTenantKey(objectKey);
    final Uri uri = Uri.parse(
      '${_baseUrl()}/storage/v1/object/$bucketId/$objectKey',
    );
    final http.Response response = await _http
        .get(uri, headers: _headers(accessToken))
        .timeout(_timeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw BackupException(
        'CLOUD_DOWNLOAD_FAILED',
        'فشل تحميل النسخة الاحتياطية (${response.statusCode}).',
      );
    }
    return response.bodyBytes;
  }

  @override
  Future<List<CloudBackupObject>> listBackups({
    required String accessToken,
    required String tenantId,
    required BackupTier tier,
  }) async {
    final String prefix = 'tenants/$tenantId/${tier.folderName}';
    final Uri uri = Uri.parse('${_baseUrl()}/storage/v1/object/list/$bucketId');
    final http.Response response = await _http
        .post(
          uri,
          headers: _headers(accessToken, contentType: 'application/json'),
          body: jsonEncode(<String, dynamic>{
            'prefix': prefix,
            'limit': 100,
            'sortBy': <String, String>{'column': 'created_at', 'order': 'desc'},
          }),
        )
        .timeout(_timeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw BackupException(
        'CLOUD_LIST_FAILED',
        'فشل قراءة قائمة النسخ السحابية (${response.statusCode})${_extractErrorDetail(response.body)}.',
      );
    }

    final Object? decoded = jsonDecode(response.body);
    if (decoded is! List) return const <CloudBackupObject>[];
    return decoded
        .whereType<Map<dynamic, dynamic>>()
        .map((Map<dynamic, dynamic> row) {
          final String name = row['name']?.toString() ?? '';
          final DateTime created =
              DateTime.tryParse(row['created_at']?.toString() ?? '')?.toUtc() ??
              DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
          final Object? meta = row['metadata'];
          final int size = meta is Map ? (meta['size'] as num?)?.toInt() ?? 0 : 0;
          return CloudBackupObject(
            objectKey: '$prefix/$name',
            tier: tier,
            createdAtUtc: created,
            sizeBytes: size,
          );
        })
        .where((CloudBackupObject obj) => obj.objectKey.endsWith('.cbk.gz'))
        .toList(growable: false);
  }

  @override
  Future<void> removeBackups({
    required String accessToken,
    required List<String> objectKeys,
  }) async {
    if (objectKeys.isEmpty) return;
    for (final String key in objectKeys) {
      _assertTenantKey(key);
    }
    final Uri uri = Uri.parse('${_baseUrl()}/storage/v1/object/$bucketId');
    final http.Response response = await _http
        .delete(
          uri,
          headers: _headers(accessToken, contentType: 'application/json'),
          body: jsonEncode(<String, dynamic>{'prefixes': objectKeys}),
        )
        .timeout(_timeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw BackupException(
        'CLOUD_PRUNE_FAILED',
        'فشل تنظيف النسخ السحابية القديمة (${response.statusCode}).',
      );
    }
  }

  static String _extractErrorDetail(String rawBody) {
    try {
      final Object? decoded = jsonDecode(rawBody);
      if (decoded is Map) {
        final String msg = (decoded['message'] ?? decoded['error'] ?? '').toString().trim();
        if (msg.isNotEmpty) return ': $msg';
      }
    } on Object {
      // Ignore non-JSON bodies.
    }
    return '';
  }

  static void _assertTenantKey(String objectKey) {
    if (!objectKey.startsWith('tenants/') || objectKey.contains('..')) {
      throw BackupException(
        'INVALID_OBJECT_KEY',
        'مسار النسخة السحابية خارج نطاق المشترك: $objectKey',
      );
    }
  }

  void dispose() {
    if (_ownsClient) {
      _http.close();
    }
  }
}
