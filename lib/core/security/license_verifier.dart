import 'dart:convert';

import 'package:classico_pro/core/config/app_config.dart';
import 'package:classico_pro/core/security/hardware_id_service.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:cryptography/cryptography.dart';

/// Pure, side-effect-free Ed25519 `CP1.<payload>.<sig>` license verifier
/// and remote-control override evaluator matching Edge Function rules 1:1.
class LicenseVerifier {
  const LicenseVerifier({
    this.publicKeyHex = AppConfig.ed25519PublicKeyHex,
  });

  final String publicKeyHex;

  static final Ed25519 _ed25519 = Ed25519();

  /// Returns `true` when the clock was rolled backwards beyond grace.
  static bool isClockTampered({
    required DateTime nowUtc,
    required DateTime? lastSeenUtc,
    Duration grace = AppConfig.clockTamperGrace,
  }) {
    if (lastSeenUtc == null) return false;
    return nowUtc.add(grace).isBefore(lastSeenUtc);
  }

  Future<LicenseState> verifyKey({
    required String rawKey,
    required String currentSerial,
    DateTime? nowUtc,
  }) async {
    final DateTime now = (nowUtc ?? DateTime.now()).toUtc();
    final String cleanSerial = HardwareIdService.normalize(currentSerial);
    final String trimmedKey = rawKey.trim();
    final List<String> parts = trimmedKey.split('.');

    if (parts.length != 3 || parts[0] != AppConfig.licensePrefix) {
      return LicenseState(
        status: LicenseStatus.invalid,
        deviceSerial: cleanSerial,
        referenceNowUtc: now,
        message: 'صيغة مفتاح التفعيل غير صالحة (يجب أن تبدأ بـ \u2066CP1.\u2069).',
      );
    }

    final List<int> payloadBytes;
    final List<int> sigBytes;
    final List<int> pubBytes;
    try {
      payloadBytes = base64Url.decode(base64Url.normalize(parts[1]));
      sigBytes = base64Url.decode(base64Url.normalize(parts[2]));
      pubBytes = hexToBytes(publicKeyHex);
    } on FormatException {
      return LicenseState(
        status: LicenseStatus.invalid,
        deviceSerial: cleanSerial,
        referenceNowUtc: now,
        message: 'تعذّر فك ترميز مفتاح التفعيل.',
      );
    }

    if (sigBytes.length != 64 || pubBytes.length != 32) {
      return LicenseState(
        status: LicenseStatus.invalid,
        deviceSerial: cleanSerial,
        referenceNowUtc: now,
        message: 'طول التوقيع الرقمي أو المفتاح العام غير صالح.',
      );
    }

    final bool signatureValid = await _ed25519.verify(
      payloadBytes,
      signature: Signature(
        sigBytes,
        publicKey: SimplePublicKey(pubBytes, type: KeyPairType.ed25519),
      ),
    );

    if (!signatureValid) {
      return LicenseState(
        status: LicenseStatus.invalid,
        deviceSerial: cleanSerial,
        referenceNowUtc: now,
        message: 'التوقيع الرقمي غير صحيح أو تم التلاعب بالمفتاح.',
      );
    }

    final LicensePayload? payload = _decodePayload(payloadBytes);
    if (payload == null) {
      return LicenseState(
        status: LicenseStatus.invalid,
        deviceSerial: cleanSerial,
        referenceNowUtc: now,
        message: 'بيانات مفتاح التفعيل تالفة أو ناقصة.',
      );
    }

    if (HardwareIdService.normalize(payload.hardwareSerial) != cleanSerial) {
      return LicenseState(
        status: LicenseStatus.invalid,
        deviceSerial: cleanSerial,
        businessName: payload.businessName,
        referenceNowUtc: now,
        message: 'هذا المفتاح مخصص لجهاز آخر (\u2066${payload.hardwareSerial}\u2069).',
      );
    }

    final DateTime? expUtc = payload.expiresEndOfDayUtc;
    if (expUtc == null) {
      return LicenseState(
        status: LicenseStatus.invalid,
        deviceSerial: cleanSerial,
        businessName: payload.businessName,
        referenceNowUtc: now,
        message: 'تاريخ انتهاء المفتاح غير صالح.',
      );
    }

    if (now.isAfter(expUtc)) {
      return LicenseState(
        status: LicenseStatus.expired,
        deviceSerial: cleanSerial,
        businessName: payload.businessName,
        expiresAtUtc: expUtc,
        referenceNowUtc: now,
        maxDevices: payload.maxDevices,
        plan: payload.plan,
        message: 'انتهت صلاحية الترخيص في \u2066${payload.expiresDate}\u2069.',
      );
    }

    return LicenseState(
      status: LicenseStatus.licensedActive,
      deviceSerial: cleanSerial,
      businessName: payload.businessName,
      expiresAtUtc: expUtc,
      referenceNowUtc: now,
      maxDevices: payload.maxDevices,
      plan: payload.plan,
      message: 'ترخيص أصلي مفعّل وموثّق بتوقيع \u2066Ed25519\u2069.',
    );
  }

  /// Applies server-controlled remote suspension/revocation/extension overrides.
  static LicenseState applyRemoteOverride({
    required LicenseState base,
    required RemoteLicenseControl? control,
    DateTime? nowUtc,
  }) {
    final DateTime now = (nowUtc ?? base.referenceNowUtc ?? DateTime.now()).toUtc();
    if (control == null) return base;
    final int effectiveMaxDevices =
        (control.maxDevices != null && control.maxDevices! > 0)
            ? control.maxDevices!.clamp(1, 50)
            : base.maxDevices;

    if (control.status == 'revoked' || control.status == 'suspended') {
      final String detail =
          (control.reason != null && control.reason!.trim().isNotEmpty)
              ? ' (${control.reason!.trim()})'
              : '';
      return LicenseState(
        status: LicenseStatus.invalid,
        deviceSerial: base.deviceSerial,
        businessName: base.businessName,
        expiresAtUtc: base.expiresAtUtc,
        referenceNowUtc: now,
        maxDevices: effectiveMaxDevices,
        plan: base.plan,
        inheritedMasterSerial: base.inheritedMasterSerial,
        inheritedTenantId: base.inheritedTenantId,
        inheritedRole: base.inheritedRole,
        inheritedBranchId: base.inheritedBranchId,
        inheritedEmployeeName: base.inheritedEmployeeName,
        inheritedPermissionsJson: base.inheritedPermissionsJson,
        message: control.status == 'revoked'
            ? 'تم إلغاء هذا الترخيص من قِبل الإدارة$detail.'
            : 'تم إيقاف هذا الترخيص مؤقتاً من قِبل الإدارة$detail.',
      );
    }

    DateTime? effectiveExp = base.expiresAtUtc;
    bool hasCloudDateChange = false;
    if (control.overrideExpiresAt != null) {
      effectiveExp = control.overrideExpiresAt;
      hasCloudDateChange = true;
    }
    if (control.adjustDays != 0 && effectiveExp != null) {
      effectiveExp = effectiveExp.add(Duration(days: control.adjustDays));
      hasCloudDateChange = true;
    }

    if (hasCloudDateChange && effectiveExp != null) {
      final String dateText = effectiveExp.toUtc().toIso8601String().substring(0, 10);
      if (now.isAfter(effectiveExp)) {
        return LicenseState(
          status: LicenseStatus.expired,
          deviceSerial: base.deviceSerial,
          businessName: base.businessName,
          expiresAtUtc: effectiveExp,
          referenceNowUtc: now,
          maxDevices: effectiveMaxDevices,
          plan: base.plan,
          inheritedMasterSerial: base.inheritedMasterSerial,
          inheritedTenantId: base.inheritedTenantId,
          inheritedRole: base.inheritedRole,
          inheritedBranchId: base.inheritedBranchId,
          inheritedEmployeeName: base.inheritedEmployeeName,
          inheritedPermissionsJson: base.inheritedPermissionsJson,
          message: 'انتهت صلاحية الترخيص في \u2066$dateText\u2069.',
        );
      }
      return LicenseState(
        status: base.status == LicenseStatus.expired
            ? LicenseStatus.licensedActive
            : base.status,
        deviceSerial: base.deviceSerial,
        businessName: base.businessName,
        expiresAtUtc: effectiveExp,
        referenceNowUtc: now,
        maxDevices: effectiveMaxDevices,
        plan: base.plan,
        inheritedMasterSerial: base.inheritedMasterSerial,
        inheritedTenantId: base.inheritedTenantId,
        inheritedRole: base.inheritedRole,
        inheritedBranchId: base.inheritedBranchId,
        inheritedEmployeeName: base.inheritedEmployeeName,
        inheritedPermissionsJson: base.inheritedPermissionsJson,
        message: base.isLinkedSubordinate
            ? 'مرتبط باشتراك (${base.businessName}).'
            : 'ترخيص أصلي مفعّل (محدّث سحابياً).',
      );
    }

    if (effectiveMaxDevices != base.maxDevices) {
      return LicenseState(
        status: base.status,
        deviceSerial: base.deviceSerial,
        businessName: base.businessName,
        expiresAtUtc: base.expiresAtUtc,
        referenceNowUtc: now,
        maxDevices: effectiveMaxDevices,
        plan: base.plan,
        message: base.message,
        inheritedMasterSerial: base.inheritedMasterSerial,
        inheritedTenantId: base.inheritedTenantId,
        inheritedRole: base.inheritedRole,
        inheritedBranchId: base.inheritedBranchId,
        inheritedEmployeeName: base.inheritedEmployeeName,
        inheritedPermissionsJson: base.inheritedPermissionsJson,
      );
    }

    return base;
  }

  static LicensePayload? _decodePayload(List<int> bytes) {
    try {
      final Object? decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) return null;
      final String? hw = decoded['hw'] as String?;
      final String? exp = decoded['exp'] as String?;
      if (hw == null || hw.trim().isEmpty || exp == null || exp.trim().isEmpty) {
        return null;
      }
      final int maxDev =
          ((decoded['max_dev'] as num?)?.toInt() ?? AppConfig.defaultMaxDevices)
              .clamp(1, 50);
      return LicensePayload(
        hardwareSerial: hw.trim(),
        businessName: (decoded['co'] as String?)?.trim().isNotEmpty == true
            ? (decoded['co'] as String).trim()
            : AppConfig.appName,
        expiresDate: exp.trim(),
        maxDevices: maxDev,
        plan: (decoded['plan'] as String?)?.trim().isNotEmpty == true
            ? (decoded['plan'] as String).trim()
            : 'custom',
        issuedDate: decoded['iat'] as String?,
      );
    } on FormatException {
      return null;
    }
  }

  static List<int> hexToBytes(String hex) {
    final String clean = hex.trim().toLowerCase();
    if (clean.length.isOdd || !RegExp(r'^[0-9a-f]+$').hasMatch(clean)) {
      throw const FormatException('Invalid hex string');
    }
    return List<int>.generate(
      clean.length ~/ 2,
      (int i) => int.parse(clean.substring(i * 2, i * 2 + 2), radix: 16),
      growable: false,
    );
  }

  static String bytesToHex(List<int> bytes) {
    final StringBuffer out = StringBuffer();
    for (final int b in bytes) {
      out.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return out.toString();
  }
}
