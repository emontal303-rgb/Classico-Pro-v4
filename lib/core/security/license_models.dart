import 'package:classico_pro/core/config/app_config.dart';

enum LicenseStatus {
  trialActive,
  licensedActive,
  expired,
  invalid,
  clockTampered,
}

const int _msPerDay = 86400000;

/// Strict canonical expiry parser shared with Edge Functions and Keygen Portal:
/// - Date-only `YYYY-MM-DD`: validates real Gregorian calendar date (rejects
///   `2027-02-31`!) and returns `YYYY-MM-DDT23:59:59.000Z`.
/// - Full ISO-8601 timestamp with `Z` or `±HH:MM`: preserves exact UTC instant.
DateTime? parseStrictExpiryUtc(String? raw) {
  if (raw == null) return null;
  final String trimmed = raw.trim();
  final RegExpMatch? dateOnly = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})$',
  ).firstMatch(trimmed);
  if (dateOnly != null) {
    final int year = int.parse(dateOnly.group(1)!);
    final int month = int.parse(dateOnly.group(2)!);
    final int day = int.parse(dateOnly.group(3)!);
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    final DateTime dt = DateTime.utc(year, month, day, 23, 59, 59);
    if (dt.year != year || dt.month != month || dt.day != day) {
      return null;
    }
    return dt;
  }
  if (!RegExp(r'(Z|[+-]\d{2}:\d{2})$', caseSensitive: false).hasMatch(trimmed)) {
    return null;
  }
  return DateTime.tryParse(trimmed)?.toUtc();
}

/// Exact remaining-days formula shared across Portal JS, Edge Functions, and App.
int computeRemainingDays({
  required DateTime? expiresAtUtc,
  required DateTime referenceNowUtc,
}) {
  if (expiresAtUtc == null) return 0;
  final int diffMs =
      expiresAtUtc.toUtc().millisecondsSinceEpoch -
      referenceNowUtc.toUtc().millisecondsSinceEpoch;
  if (diffMs <= 0) return 0;
  return (diffMs / _msPerDay).ceil();
}

/// Decoded payload of a signed `CP1.<base64url(payload)>.<base64url(sig)>` key.
class LicensePayload {
  const LicensePayload({
    required this.hardwareSerial,
    required this.businessName,
    required this.expiresDate,
    required this.maxDevices,
    required this.plan,
    this.issuedDate,
  });

  final String hardwareSerial;
  final String businessName;
  final String expiresDate;
  final int maxDevices;
  final String plan;
  final String? issuedDate;

  DateTime? get expiresEndOfDayUtc => parseStrictExpiryUtc(expiresDate);
}

/// Remote override metadata fetched via `device-exchange-token`.
class RemoteLicenseControl {
  const RemoteLicenseControl({
    required this.status,
    this.overrideExpiresAt,
    this.adjustDays = 0,
    this.maxDevices,
    this.reason,
    this.keyHash,
  });

  final String status;
  final DateTime? overrideExpiresAt;
  final int adjustDays;
  final int? maxDevices;
  final String? reason;

  /// SHA-256 hash of the `CP1` key that this cached control applies to.
  /// Allows renewing with a *different* key to clear stale expiry overrides
  /// without letting a suspended/revoked key erase its own revocation.
  final String? keyHash;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'status': status,
    'override_expires_at': overrideExpiresAt?.toUtc().toIso8601String(),
    'adjust_days': adjustDays,
    'max_devices': maxDevices,
    'reason': reason,
    'key_hash': keyHash,
  };

  factory RemoteLicenseControl.fromJson(Map<String, dynamic> json) {
    final String? expRaw = json['override_expires_at'] as String?;
    return RemoteLicenseControl(
      status: (json['status'] as String? ?? 'active').toLowerCase(),
      overrideExpiresAt: parseStrictExpiryUtc(expRaw),
      adjustDays: (json['adjust_days'] as num?)?.toInt() ?? 0,
      maxDevices: (json['max_devices'] as num?)?.toInt(),
      reason: json['reason'] as String?,
      keyHash: json['key_hash'] as String?,
    );
  }
}

/// Immutable licensing state exposed by `licenseProvider` (Riverpod v3).
class LicenseState {
  const LicenseState({
    required this.status,
    required this.deviceSerial,
    this.businessName = AppConfig.appName,
    this.expiresAtUtc,
    this.referenceNowUtc,
    this.maxDevices = AppConfig.defaultMaxDevices,
    this.plan = 'trial',
    this.message = '',
    this.inheritedMasterSerial,
    this.inheritedTenantId,
    this.inheritedRole,
    this.inheritedBranchId,
    this.inheritedEmployeeName,
    this.inheritedPermissionsJson,
    this.isHydrating = false,
  });

  final LicenseStatus status;
  final String deviceSerial;
  final String businessName;
  final DateTime? expiresAtUtc;

  /// Authoritative UTC reference clock (server-offset adjusted when synced).
  final DateTime? referenceNowUtc;
  final int maxDevices;
  final String plan;
  final String message;
  final String? inheritedMasterSerial;
  final String? inheritedTenantId;
  final String? inheritedRole;
  final String? inheritedBranchId;
  final String? inheritedEmployeeName;
  final String? inheritedPermissionsJson;
  final bool isHydrating;

  bool get isLinkedSubordinate =>
      inheritedMasterSerial != null && inheritedMasterSerial!.isNotEmpty;

  bool get isAllowed =>
      status == LicenseStatus.trialActive ||
      status == LicenseStatus.licensedActive;

  int get remainingDays => computeRemainingDays(
    expiresAtUtc: expiresAtUtc,
    referenceNowUtc: (referenceNowUtc ?? DateTime.now()).toUtc(),
  );

  String? get expiresDateIso =>
      expiresAtUtc?.toUtc().toIso8601String().substring(0, 10);
}

/// Pending consent-based link request addressed to this device.
class IncomingLinkRequest {
  const IncomingLinkRequest({
    required this.id,
    required this.businessName,
    required this.employeeName,
    required this.role,
    required this.platform,
    required this.expiresAtUtc,
  });

  final String id;
  final String businessName;
  final String employeeName;
  final String role;
  final String platform;
  final DateTime expiresAtUtc;

  factory IncomingLinkRequest.fromJson(Map<String, dynamic> json) {
    return IncomingLinkRequest(
      id: json['id']?.toString() ?? '',
      businessName: json['business_name']?.toString() ?? AppConfig.appName,
      employeeName: json['employee_name']?.toString() ?? 'موظف',
      role: json['role']?.toString() ?? 'cashier',
      platform: json['platform']?.toString() ?? 'android',
      expiresAtUtc:
          parseStrictExpiryUtc(json['expires_at']?.toString()) ??
          DateTime.now().toUtc().add(const Duration(hours: 24)),
    );
  }
}
