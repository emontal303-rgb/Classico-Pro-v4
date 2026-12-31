import 'dart:convert';

import 'package:classico_pro/core/config/app_config.dart';
import 'package:classico_pro/core/security/device_session_auth_service.dart';
import 'package:classico_pro/core/security/hardware_id_service.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/security/license_state_storage.dart';
import 'package:http/http.dart' as http;

/// Represents a pending link request sent by the Master device awaiting consent
/// on the target employee device.
class OutgoingLinkRequest {
  const OutgoingLinkRequest({
    required this.id,
    required this.targetSerial,
    required this.employeeName,
    required this.platform,
    required this.role,
    required this.createdAtUtc,
  });

  final String id;
  final String targetSerial;
  final String employeeName;
  final String platform;
  final String role;
  final DateTime createdAtUtc;

  factory OutgoingLinkRequest.fromJson(Map<String, dynamic> j) =>
      OutgoingLinkRequest(
        id: (j['id'] ?? '').toString(),
        targetSerial: (j['target_serial'] ?? '').toString(),
        employeeName: (j['employee_name'] ?? '').toString(),
        platform: (j['platform'] ?? 'android').toString(),
        role: (j['role'] ?? 'cashier').toString(),
        createdAtUtc:
            DateTime.tryParse((j['created_at'] ?? '').toString())?.toUtc() ??
            DateTime.now().toUtc(),
      );
}

/// Calls the hardened Master-only Supabase Postgres RPCs (`rpc_create_device_link_request`,
/// `rpc_cancel_device_link_request`, `rpc_master_revoke_linked_device`) with
/// automatic JWT refresh.
class MasterDeviceLinkingClient {
  MasterDeviceLinkingClient({
    required this.authService,
    required this.storage,
  });

  final DeviceSessionAuthService authService;
  final LicenseStateStorage storage;

  String _baseUrl() => AppConfig.supabaseUrl.replaceAll(RegExp(r'/+$'), '');

  Map<String, String> _headers(String token) => <String, String>{
    'apikey': AppConfig.supabaseAnonKey,
    'Authorization': 'Bearer $token',
    'Content-Type': 'application/json',
  };

  Future<DeviceSessionToken> _freshMasterToken({
    required LicenseState license,
    bool forceRefresh = false,
  }) async {
    if (!AppConfig.isCloudConfigured) {
      throw StateError('السحابة غير مهيأة حالياً.');
    }
    final DeviceSessionToken? cached = await authService.readCachedSession();
    if (!forceRefresh &&
        cached != null &&
        cached.accessToken.isNotEmpty &&
        !cached.needsRefresh) {
      return cached;
    }
    final String? savedKey = await storage.readLicenseKey();
    if (savedKey != null &&
        savedKey.isNotEmpty &&
        license.deviceSerial.isNotEmpty) {
      return authService.exchangeMaster(
        deviceSerial: license.deviceSerial,
        licenseKey: savedKey,
      );
    }
    if (cached != null && cached.accessToken.isNotEmpty) return cached;
    throw StateError('لا توجد جلسة سحابية مفعّلة لهذا الجهاز.');
  }

  Future<List<OutgoingLinkRequest>> fetchOutgoingPending({
    required LicenseState license,
  }) async {
    if (!AppConfig.isCloudConfigured || license.isLinkedSubordinate) {
      return const <OutgoingLinkRequest>[];
    }
    final DeviceSessionToken tok = await _freshMasterToken(license: license);
    final Uri uri = Uri.parse(
      '${_baseUrl()}/rest/v1/device_link_requests'
      '?select=id,target_serial,employee_name,platform,role,created_at'
      '&status=eq.pending&order=created_at.desc',
    );
    http.Response resp = await http
        .get(uri, headers: _headers(tok.accessToken))
        .timeout(const Duration(seconds: 12));
    if (resp.statusCode == 401 || resp.statusCode == 400) {
      final DeviceSessionToken refTok = await _freshMasterToken(
        license: license,
        forceRefresh: true,
      );
      resp = await http
          .get(uri, headers: _headers(refTok.accessToken))
          .timeout(const Duration(seconds: 12));
    }
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      return const <OutgoingLinkRequest>[];
    }
    final Object? decoded = jsonDecode(resp.body);
    if (decoded is! List) return const <OutgoingLinkRequest>[];
    return decoded
        .whereType<Map<dynamic, dynamic>>()
        .map((m) => OutgoingLinkRequest.fromJson(Map<String, dynamic>.from(m)))
        .where((r) => r.id.isNotEmpty)
        .toList(growable: false);
  }

  Future<void> createLinkRequest({
    required LicenseState license,
    required String targetSerial,
    required String employeeName,
    required String platform,
    required String role,
    required Map<String, dynamic> permissionsPayload,
    String? branchId,
  }) async {
    final String cleanTarget = HardwareIdService.normalize(targetSerial);
    final DeviceSessionToken tok = await _freshMasterToken(license: license);
    final Uri uri = Uri.parse(
      '${_baseUrl()}/rest/v1/rpc/rpc_create_device_link_request',
    );
    final String body = jsonEncode(<String, Object?>{
      'p_target_serial': cleanTarget,
      'p_employee_name': employeeName.trim(),
      'p_platform': platform,
      'p_role': role,
      'p_permissions_json': permissionsPayload,
      'p_branch_id': branchId,
    });
    http.Response resp = await http
        .post(uri, headers: _headers(tok.accessToken), body: body)
        .timeout(const Duration(seconds: 15));
    if (resp.statusCode == 401) {
      final DeviceSessionToken refTok = await _freshMasterToken(
        license: license,
        forceRefresh: true,
      );
      resp = await http
          .post(uri, headers: _headers(refTok.accessToken), body: body)
          .timeout(const Duration(seconds: 15));
    }
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw StateError(_parseError(resp.body, resp.statusCode));
    }
  }

  Future<void> cancelLinkRequest({
    required LicenseState license,
    required String requestId,
  }) async {
    final DeviceSessionToken tok = await _freshMasterToken(license: license);
    final Uri uri = Uri.parse(
      '${_baseUrl()}/rest/v1/rpc/rpc_cancel_device_link_request',
    );
    final http.Response resp = await http
        .post(
          uri,
          headers: _headers(tok.accessToken),
          body: jsonEncode(<String, Object?>{'p_request_id': requestId}),
        )
        .timeout(const Duration(seconds: 12));
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw StateError(_parseError(resp.body, resp.statusCode));
    }
  }

  Future<void> revokeLinkedDevice({
    required LicenseState license,
    required String employeeSerial,
  }) async {
    final DeviceSessionToken tok = await _freshMasterToken(license: license);
    final Uri uri = Uri.parse(
      '${_baseUrl()}/rest/v1/rpc/rpc_master_revoke_linked_device',
    );
    final http.Response resp = await http
        .post(
          uri,
          headers: _headers(tok.accessToken),
          body: jsonEncode(<String, Object?>{
            'p_employee_serial': HardwareIdService.normalize(employeeSerial),
          }),
        )
        .timeout(const Duration(seconds: 12));
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw StateError(_parseError(resp.body, resp.statusCode));
    }
  }

  static String _parseError(String raw, int status) {
    try {
      final Object? d = jsonDecode(raw);
      if (d is Map) {
        final String msg = (d['message'] ?? d['error'] ?? '').toString().trim();
        if (msg.isNotEmpty) return msg;
      }
    } on Object {
      // Fallback below.
    }
    return 'فشل الاتصال بالسيرفر ($status).';
  }
}
