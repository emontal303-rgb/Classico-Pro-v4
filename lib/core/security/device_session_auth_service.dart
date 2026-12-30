import 'dart:async';
import 'dart:convert';

import 'package:classico_pro/core/config/app_config.dart';
import 'package:classico_pro/core/security/hardware_id_service.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/security/license_verifier.dart';
import 'package:classico_pro/core/security/secure_kv_store.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

/// Server-signed short-lived JWT session returned by `device-exchange-token`.
class DeviceSessionToken {
  const DeviceSessionToken({
    required this.accessToken,
    required this.expiresAtUtc,
    required this.tenantId,
    required this.deviceId,
    required this.role,
    required this.isMaster,
    this.branchId,
    this.businessName,
    this.masterSerial,
    this.employeeName,
    this.permissionsJson,
    this.effectiveExpiresAtUtc,
    this.serverNowUtc,
    this.maxDevices,
    this.licenseStatus,
  });

  final String accessToken;
  final DateTime expiresAtUtc;
  final String tenantId;
  final String deviceId;
  final String role;
  final bool isMaster;
  final String? branchId;
  final String? businessName;
  final String? masterSerial;
  final String? employeeName;
  final Map<String, dynamic>? permissionsJson;
  final DateTime? effectiveExpiresAtUtc;
  final DateTime? serverNowUtc;
  final int? maxDevices;
  final String? licenseStatus;

  bool get needsRefresh => DateTime.now()
      .toUtc()
      .add(AppConfig.sessionRefreshMargin)
      .isAfter(expiresAtUtc);

  Map<String, dynamic> toJson() => <String, dynamic>{
    'access_token': accessToken,
    'expires_at': expiresAtUtc.toUtc().toIso8601String(),
    'tenant_id': tenantId,
    'device_id': deviceId,
    'role': role,
    'is_master': isMaster,
    'branch_id': branchId,
    'business_name': businessName,
    'master_serial': masterSerial,
    'employee_name': employeeName,
    'permissions_json': permissionsJson,
    'effective_expires_at': effectiveExpiresAtUtc?.toUtc().toIso8601String(),
    'server_now_utc': serverNowUtc?.toUtc().toIso8601String(),
    'max_devices': maxDevices,
    'license_status': licenseStatus,
  };

  factory DeviceSessionToken.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic>? perms = json['permissions_json'] is Map
        ? Map<String, dynamic>.from(json['permissions_json'] as Map)
        : null;
    return DeviceSessionToken(
      accessToken: json['access_token']?.toString() ?? '',
      expiresAtUtc:
          parseStrictExpiryUtc(json['expires_at']?.toString()) ??
          DateTime.now().toUtc(),
      tenantId: json['tenant_id']?.toString() ?? '',
      deviceId: json['device_id']?.toString() ?? '',
      role: json['role']?.toString() ?? 'viewer',
      isMaster: json['is_master'] == true,
      branchId: json['branch_id'] as String?,
      businessName: json['business_name'] as String?,
      masterSerial: json['master_serial'] as String?,
      employeeName: json['employee_name'] as String?,
      permissionsJson: perms,
      effectiveExpiresAtUtc: parseStrictExpiryUtc(
        json['effective_expires_at']?.toString(),
      ),
      serverNowUtc: parseStrictExpiryUtc(json['server_now_utc']?.toString()),
      maxDevices: (json['max_devices'] as num?)?.toInt(),
      licenseStatus: json['license_status'] as String?,
    );
  }
}

/// Manages per-install Ed25519 device proof keys (single-flight locked),
/// short-lived JWT exchange, authoritative `rpc_server_now()`, and server-side
/// self-unlink (`rpc_unlink_self_device`).
class DeviceSessionAuthService {
  DeviceSessionAuthService({required this.vault, http.Client? httpClient})
    : _http = httpClient ?? http.Client(),
      _ownsClient = httpClient == null;

  static const String _kDeviceSeedHex = 'cp_device_proof_seed_hex_v1';
  static const String _kCachedSession = 'cp_device_jwt_session_v1';
  static const Duration _timeout = Duration(seconds: 10);

  final SecureKvStore vault;
  final http.Client _http;
  final bool _ownsClient;
  final Ed25519 _ed25519 = Ed25519();
  Future<SimpleKeyPair>? _keyPairInFlight;

  void dispose() {
    if (_ownsClient) {
      _http.close();
    }
  }

  /// Single-flight hardware-bound Ed25519 proof keypair loader/generator.
  Future<SimpleKeyPair> getOrCreateDeviceKeyPair() {
    return _keyPairInFlight ??= _loadOrCreateKeyPair().whenComplete(() {
      _keyPairInFlight = null;
    });
  }

  Future<SimpleKeyPair> _loadOrCreateKeyPair() async {
    final String? savedSeedHex = await vault.read(_kDeviceSeedHex);
    if (savedSeedHex != null && savedSeedHex.length == 64) {
      final List<int> seed = LicenseVerifier.hexToBytes(savedSeedHex);
      return _ed25519.newKeyPairFromSeed(seed);
    }
    final SimpleKeyPair pair = await _ed25519.newKeyPair();
    final List<int> seed = await pair.extractPrivateKeyBytes();
    await vault.write(_kDeviceSeedHex, LicenseVerifier.bytesToHex(seed));
    return pair;
  }

  Future<String> getDevicePublicKeyHex() async {
    final SimpleKeyPair pair = await getOrCreateDeviceKeyPair();
    final SimplePublicKey pub = await pair.extractPublicKey();
    return LicenseVerifier.bytesToHex(pub.bytes);
  }

  Future<String> signProofMessage(String message) async {
    final SimpleKeyPair pair = await getOrCreateDeviceKeyPair();
    final Signature sig = await _ed25519.sign(
      utf8.encode(message),
      keyPair: pair,
    );
    return base64Url.encode(sig.bytes).replaceAll('=', '');
  }

  String _baseUrl() => AppConfig.supabaseUrl.replaceAll(RegExp(r'/+$'), '');

  /// Fetches authoritative UTC time from `public.rpc_server_now()`.
  Future<DateTime?> fetchServerNowUtc() async {
    if (!AppConfig.isCloudConfigured) return null;
    final Uri uri = Uri.parse('${_baseUrl()}/rest/v1/rpc/rpc_server_now');
    final http.Response response = await _http
        .post(
          uri,
          headers: <String, String>{
            'Content-Type': 'application/json',
            'apikey': AppConfig.supabaseAnonKey,
          },
          body: '{}',
        )
        .timeout(_timeout);
    if (response.statusCode < 200 || response.statusCode >= 300) return null;
    try {
      final Object? decoded = jsonDecode(response.body);
      if (decoded is String) return parseStrictExpiryUtc(decoded);
    } on FormatException {
      return null;
    }
    return null;
  }

  /// Releases this subordinate device's paid `max_devices` seat on the server.
  Future<void> revokeSelfOnServer() async {
    if (!AppConfig.isCloudConfigured) return;
    final DeviceSessionToken? session = await readCachedSession();
    if (session == null || session.isMaster || session.accessToken.isEmpty) {
      return;
    }
    final Uri uri = Uri.parse('${_baseUrl()}/rest/v1/rpc/rpc_unlink_self_device');
    await _http
        .post(
          uri,
          headers: <String, String>{
            'Content-Type': 'application/json',
            'apikey': AppConfig.supabaseAnonKey,
            'Authorization': 'Bearer ${session.accessToken}',
          },
          body: '{}',
        )
        .timeout(_timeout);
  }

  Future<Map<String, dynamic>> callExchangeFunction(
    Map<String, dynamic> body,
  ) async {
    if (!AppConfig.isCloudConfigured) {
      throw StateError('CLOUD_NOT_CONFIGURED');
    }
    final Uri uri = Uri.parse('${_baseUrl()}/functions/v1/device-exchange-token');
    final http.Response response = await _http
        .post(
          uri,
          headers: <String, String>{
            'Content-Type': 'application/json',
            'apikey': AppConfig.supabaseAnonKey,
          },
          body: jsonEncode(body),
        )
        .timeout(_timeout);

    final Map<String, dynamic> decoded = _decodeObjectSafe(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw DeviceAuthException(
        statusCode: response.statusCode,
        message: decoded['error']?.toString() ?? 'فشل التحقق من الجهاز.',
        remoteStatus: decoded['status']?.toString(),
        reason: decoded['reason']?.toString(),
        serverNowUtc: parseStrictExpiryUtc(
          decoded['server_now_utc']?.toString(),
        ),
      );
    }
    return decoded;
  }

  Map<String, dynamic> _decodeObjectSafe(String raw) {
    if (raw.trim().isEmpty) return <String, dynamic>{};
    try {
      final Object? parsed = jsonDecode(raw);
      if (parsed is Map) return Map<String, dynamic>.from(parsed);
    } on FormatException {
      return <String, dynamic>{};
    }
    return <String, dynamic>{};
  }

  Future<DeviceSessionToken> exchangeMaster({
    required String deviceSerial,
    required String licenseKey,
  }) async {
    final String cleanSerial = HardwareIdService.normalize(deviceSerial);
    final int ts = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
    final String pubHex = await getDevicePublicKeyHex();
    final String sig = await signProofMessage('exchange_master|$cleanSerial|$ts');
    final Map<String, dynamic> json = await callExchangeFunction(
      <String, dynamic>{
        'action': 'exchange_master',
        'device_serial': cleanSerial,
        'license_key': licenseKey.trim(),
        'device_public_key': pubHex,
        'timestamp': ts,
        'signature': sig,
        'platform': HardwareIdService.platformKey(),
      },
    );
    final DeviceSessionToken session = DeviceSessionToken.fromJson(json);
    await vault.write(_kCachedSession, jsonEncode(session.toJson()));
    return session;
  }

  Future<DeviceSessionToken> exchangeLinked({
    required String deviceSerial,
  }) async {
    final String cleanSerial = HardwareIdService.normalize(deviceSerial);
    final int ts = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
    final String pubHex = await getDevicePublicKeyHex();
    final String sig = await signProofMessage('exchange_linked|$cleanSerial|$ts');
    final Map<String, dynamic> json = await callExchangeFunction(
      <String, dynamic>{
        'action': 'exchange_linked',
        'device_serial': cleanSerial,
        'device_public_key': pubHex,
        'timestamp': ts,
        'signature': sig,
      },
    );
    final DeviceSessionToken session = DeviceSessionToken.fromJson(json);
    await vault.write(_kCachedSession, jsonEncode(session.toJson()));
    return session;
  }

  Future<DeviceSessionToken?> readCachedSession() async {
    final String? raw = await vault.read(_kCachedSession);
    if (raw == null || raw.isEmpty) return null;
    try {
      final Object? parsed = jsonDecode(raw);
      if (parsed is Map) {
        return DeviceSessionToken.fromJson(Map<String, dynamic>.from(parsed));
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  Future<void> clearSession() => vault.delete(_kCachedSession);
}

class DeviceAuthException implements Exception {
  const DeviceAuthException({
    required this.statusCode,
    required this.message,
    this.remoteStatus,
    this.reason,
    this.serverNowUtc,
  });

  final int statusCode;
  final String message;
  final String? remoteStatus;
  final String? reason;
  final DateTime? serverNowUtc;

  @override
  String toString() => 'DeviceAuthException($statusCode): $message';
}

final Provider<DeviceSessionAuthService> deviceSessionAuthProvider =
    Provider<DeviceSessionAuthService>((Ref ref) {
      final DeviceSessionAuthService service = DeviceSessionAuthService(
        vault: ref.watch(secureKvStoreProvider),
      );
      ref.onDispose(service.dispose);
      return service;
    });
