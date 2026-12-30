import 'dart:convert';

import 'package:classico_pro/core/config/app_config.dart';
import 'package:classico_pro/core/security/device_session_auth_service.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/security/secure_kv_store.dart';
import 'package:crypto/crypto.dart';

/// Persistence helper for `LicenseService` covering `CP1` keys, SHA-256
/// key-scoped remote controls, server clock offset, and monotonic clock checks.
class LicenseStateStorage {
  const LicenseStateStorage(this.vault);

  static const String kLicenseKey = 'cp_signed_license_v1';
  static const String kTrialStartMs = 'cp_trial_start_ms_v1';
  static const String kLastSeenClockMs = 'cp_last_seen_clock_ms_v1';
  static const String kServerClockOffsetMs = 'cp_server_clock_offset_ms_v1';
  static const String kRemoteCtrlJson = 'cp_remote_license_ctrl_v1';
  static const String kInheritedJson = 'cp_inherited_license_v1';

  final SecureKvStore vault;

  static String hashKey(String rawKey) =>
      sha256.convert(utf8.encode(rawKey.trim())).toString();

  Future<String?> readLicenseKey() => vault.read(kLicenseKey);
  Future<void> writeLicenseKey(String key) => vault.write(kLicenseKey, key);
  Future<void> deleteLicenseKey() => vault.delete(kLicenseKey);

  Future<DateTime?> readLastSeenClockUtc() async {
    final int? ms = int.tryParse(await vault.read(kLastSeenClockMs) ?? '');
    return ms != null
        ? DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true)
        : null;
  }

  /// Persists the monotonic high-water mark so local clock tampering can never
  /// rewind `_kLastSeenClockMs` backwards.
  Future<void> advanceLastSeenClockUtc(DateTime candidateUtc) async {
    final DateTime? existing = await readLastSeenClockUtc();
    if (existing == null || candidateUtc.isAfter(existing)) {
      await vault.write(
        kLastSeenClockMs,
        candidateUtc.toUtc().millisecondsSinceEpoch.toString(),
      );
    }
  }

  Future<void> setAuthoritativeServerClockUtc(DateTime serverNowUtc) async {
    final int offsetMs =
        serverNowUtc.toUtc().millisecondsSinceEpoch -
        DateTime.now().toUtc().millisecondsSinceEpoch;
    await vault.write(kServerClockOffsetMs, offsetMs.toString());
    // Server time is authoritative (allows recovery from dead CMOS battery).
    await vault.write(
      kLastSeenClockMs,
      serverNowUtc.toUtc().millisecondsSinceEpoch.toString(),
    );
  }

  Future<DateTime> readEffectiveNowUtc({DateTime? overrideUtc}) async {
    if (overrideUtc != null) return overrideUtc.toUtc();
    final int offsetMs =
        int.tryParse(await vault.read(kServerClockOffsetMs) ?? '') ?? 0;
    return DateTime.fromMillisecondsSinceEpoch(
      DateTime.now().toUtc().millisecondsSinceEpoch + offsetMs,
      isUtc: true,
    );
  }

  Future<RemoteLicenseControl?> readRemoteControl() async {
    final String? raw = await vault.read(kRemoteCtrlJson);
    if (raw == null || raw.isEmpty) return null;
    try {
      final Object? parsed = jsonDecode(raw);
      if (parsed is Map) {
        return RemoteLicenseControl.fromJson(Map<String, dynamic>.from(parsed));
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  Future<void> writeRemoteControl(RemoteLicenseControl ctrl) =>
      vault.write(kRemoteCtrlJson, jsonEncode(ctrl.toJson()));

  Future<void> clearRemoteControl() => vault.delete(kRemoteCtrlJson);

  Future<void> writeInheritedSession(DeviceSessionToken session) =>
      vault.write(kInheritedJson, jsonEncode(session.toJson()));

  Future<void> clearInheritedSession() => vault.delete(kInheritedJson);

  Future<LicenseState?> readCachedInherited(
    String serial,
    DateTime nowUtc,
  ) async {
    final String? raw = await vault.read(kInheritedJson);
    if (raw == null || raw.isEmpty) return null;
    try {
      final Object? parsed = jsonDecode(raw);
      if (parsed is! Map) return null;
      final DeviceSessionToken tok = DeviceSessionToken.fromJson(
        Map<String, dynamic>.from(parsed),
      );
      final DateTime? expUtc = tok.effectiveExpiresAtUtc;
      final bool expired = expUtc != null && nowUtc.isAfter(expUtc);
      return LicenseState(
        status: expired ? LicenseStatus.expired : LicenseStatus.licensedActive,
        deviceSerial: serial,
        businessName: tok.businessName ?? AppConfig.appName,
        expiresAtUtc: expUtc,
        referenceNowUtc: nowUtc,
        maxDevices: tok.maxDevices ?? AppConfig.defaultMaxDevices,
        plan: 'linked',
        inheritedMasterSerial: tok.masterSerial ?? 'MASTER',
        inheritedTenantId: tok.tenantId,
        inheritedRole: tok.role,
        inheritedBranchId: tok.branchId,
        inheritedEmployeeName: tok.employeeName,
        inheritedPermissionsJson: tok.permissionsJson != null
            ? jsonEncode(tok.permissionsJson)
            : null,
        message: expired
            ? 'انتهت صلاحية اشتراك الجهاز الرئيسي المرتبط.'
            : 'مرتبط باشتراك (${tok.businessName ?? AppConfig.appName}).',
      );
    } on FormatException {
      return null;
    }
  }

  Future<DateTime> readOrInitTrialStartUtc(DateTime nowUtc) async {
    final int? savedTrialMs = int.tryParse(
      await vault.read(kTrialStartMs) ?? '',
    );
    if (savedTrialMs != null) {
      return DateTime.fromMillisecondsSinceEpoch(savedTrialMs, isUtc: true);
    }
    await vault.write(kTrialStartMs, nowUtc.millisecondsSinceEpoch.toString());
    return nowUtc;
  }
}
