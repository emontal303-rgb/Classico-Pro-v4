import 'dart:convert';

import 'package:classico_pro/core/config/app_config.dart';
import 'package:classico_pro/core/security/device_session_auth_service.dart';
import 'package:http/http.dart' as http;

/// Safe public staff record returned by `device-verify-staff` (never includes
/// raw `password_hash` or `pin_hash`!).
class VerifiedCloudStaff {
  const VerifiedCloudStaff({
    required this.id,
    required this.tenantId,
    required this.username,
    required this.displayName,
    required this.role,
    required this.isProtectedAdmin,
    this.branchId,
    this.permissionsJson = const <String, dynamic>{},
  });

  final String id;
  final String tenantId;
  final String? branchId;
  final String username;
  final String displayName;
  final String role;
  final bool isProtectedAdmin;
  final Map<String, dynamic> permissionsJson;

  factory VerifiedCloudStaff.fromJson(Map<String, dynamic> json) {
    final Object? rawPerms = json['permissions_json'];
    return VerifiedCloudStaff(
      id: json['id']?.toString() ?? '',
      tenantId: json['tenant_id']?.toString() ?? '',
      branchId: json['branch_id']?.toString(),
      username: json['username']?.toString() ?? '',
      displayName: json['display_name']?.toString() ?? '',
      role: json['role']?.toString() ?? 'cashier',
      isProtectedAdmin: json['is_protected_admin'] == true,
      permissionsJson: rawPerms is Map
          ? Map<String, dynamic>.from(rawPerms)
          : const <String, dynamic>{},
    );
  }
}

/// Verifies employee credentials online via Edge Function `device-verify-staff`
/// so a linked Android/Windows device can authenticate any staff member (like
/// "محمد") with the exact same password or PIN created on the Master PC.
abstract final class StaffCloudVerifier {
  static const Duration _timeout = Duration(seconds: 10);

  static Future<VerifiedCloudStaff?> verifyPassword({
    required DeviceSessionAuthService sessionAuth,
    required String username,
    required String password,
  }) => _invoke(
    sessionAuth: sessionAuth,
    payload: <String, dynamic>{
      'mode': 'password',
      'username': username.trim().toLowerCase(),
      'password': password,
    },
  );

  static Future<VerifiedCloudStaff?> verifyPin({
    required DeviceSessionAuthService sessionAuth,
    required String pin,
  }) => _invoke(
    sessionAuth: sessionAuth,
    payload: <String, dynamic>{'mode': 'pin', 'pin': pin.trim()},
  );

  static Future<VerifiedCloudStaff?> _invoke({
    required DeviceSessionAuthService sessionAuth,
    required Map<String, dynamic> payload,
  }) async {
    if (!AppConfig.isCloudConfigured) return null;
    final DeviceSessionToken? session = await sessionAuth.readCachedSession();
    if (session == null || session.accessToken.isEmpty) return null;
    final String base = AppConfig.supabaseUrl.replaceAll(RegExp(r'/+$'), '');
    final Uri uri = Uri.parse('$base/functions/v1/device-verify-staff');
    try {
      final http.Response res = await http
          .post(
            uri,
            headers: <String, String>{
              'Content-Type': 'application/json',
              'apikey': AppConfig.supabaseAnonKey,
              'Authorization': 'Bearer ${session.accessToken}',
            },
            body: jsonEncode(payload),
          )
          .timeout(_timeout);
      if (res.statusCode != 200) return null;
      final Object? decoded = jsonDecode(res.body);
      if (decoded is! Map || decoded['ok'] != true) return null;
      final Object? rawUser = decoded['user'];
      if (rawUser is! Map) return null;
      final VerifiedCloudStaff staff = VerifiedCloudStaff.fromJson(
        Map<String, dynamic>.from(rawUser),
      );
      return staff.id.isEmpty ? null : staff;
    } on Object {
      return null;
    }
  }
}
