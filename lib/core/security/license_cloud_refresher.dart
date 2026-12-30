import 'package:classico_pro/core/security/device_session_auth_service.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/security/license_state_storage.dart';
import 'package:classico_pro/core/security/license_verifier.dart';

/// Remote session refresh helpers for [LicenseService] keeping the main
/// notifier focused on initialization, activation, and unlink orchestration.
abstract final class LicenseCloudRefresher {
  /// Scopes a cached remote control entry to [keyHash] so renewing with a
  /// different key clears stale expiry overrides while preserving suspensions.
  static RemoteLicenseControl? scopeControlForKey(
    RemoteLicenseControl? ctrl,
    String keyHash,
  ) {
    if (ctrl == null) return null;
    if (ctrl.status == 'suspended' || ctrl.status == 'revoked') return ctrl;
    if (ctrl.keyHash != null && ctrl.keyHash != keyHash) return null;
    return ctrl;
  }

  /// Refreshes a master license session with the server, returning the updated
  /// [LicenseState] if still current (or `null` when stale/offline/unchanged).
  static Future<LicenseState?> refreshMasterSession({
    required DeviceSessionAuthService auth,
    required LicenseStateStorage storage,
    required bool Function() isCurrent,
    required String serial,
    required String licenseKey,
    required String keyHash,
    required LicenseState verified,
    required DateTime nowUtc,
  }) async {
    try {
      final DeviceSessionToken token = await auth.exchangeMaster(
        deviceSerial: serial,
        licenseKey: licenseKey,
      );
      if (!isCurrent()) return null;
      final DateTime effectiveNow = token.serverNowUtc ?? nowUtc;
      if (token.serverNowUtc != null) {
        await storage.setAuthoritativeServerClockUtc(token.serverNowUtc!);
      }
      final RemoteLicenseControl ctrl = RemoteLicenseControl(
        status: token.licenseStatus ?? 'active',
        overrideExpiresAt: token.effectiveExpiresAtUtc,
        maxDevices: token.maxDevices,
        keyHash: keyHash,
      );
      await storage.writeRemoteControl(ctrl);
      if (!isCurrent()) return null;
      return LicenseVerifier.applyRemoteOverride(
        base: verified,
        control: ctrl,
        nowUtc: effectiveNow,
      );
    } on DeviceAuthException catch (e) {
      if (!isCurrent()) return null;
      if (e.serverNowUtc != null) {
        await storage.setAuthoritativeServerClockUtc(e.serverNowUtc!);
      }
      if (e.remoteStatus == 'suspended' || e.remoteStatus == 'revoked') {
        final RemoteLicenseControl ctrl = RemoteLicenseControl(
          status: e.remoteStatus!,
          reason: e.reason,
          keyHash: keyHash,
        );
        await storage.writeRemoteControl(ctrl);
        if (!isCurrent()) return null;
        return LicenseVerifier.applyRemoteOverride(
          base: verified,
          control: ctrl,
          nowUtc: e.serverNowUtc ?? nowUtc,
        );
      }
      return null;
    } on Object {
      // Offline / transient network failure — preserve valid Ed25519 state.
      return null;
    }
  }

  /// Refreshes a linked subordinate session with the server, returning the
  /// updated [LicenseState] if still current (or `null` when stale/offline).
  static Future<LicenseState?> refreshLinkedSession({
    required DeviceSessionAuthService auth,
    required LicenseStateStorage storage,
    required bool Function() isCurrent,
    required String serial,
    required DateTime nowUtc,
  }) async {
    try {
      final DeviceSessionToken token = await auth.exchangeLinked(
        deviceSerial: serial,
      );
      if (!isCurrent()) return null;
      await storage.writeInheritedSession(token);
      await storage.clearRemoteControl(); // Clears prior suspension on reactivate.
      final DateTime effectiveNow = token.serverNowUtc ?? nowUtc;
      if (token.serverNowUtc != null) {
        await storage.setAuthoritativeServerClockUtc(token.serverNowUtc!);
      }
      final LicenseState? refreshed = await storage.readCachedInherited(
        serial,
        effectiveNow,
      );
      return isCurrent() ? refreshed : null;
    } on DeviceAuthException catch (e) {
      if (!isCurrent()) return null;
      if (e.statusCode == 403) {
        await storage.writeRemoteControl(
          RemoteLicenseControl(
            status: e.remoteStatus ?? 'revoked',
            reason: e.reason ?? e.message,
          ),
        );
        if (!isCurrent()) return null;
        return LicenseState(
          status: LicenseStatus.invalid,
          deviceSerial: serial,
          referenceNowUtc: e.serverNowUtc ?? nowUtc,
          message: e.message,
        );
      }
      return null;
    } on Object {
      // Offline — preserve cached inherited state until next check.
      return null;
    }
  }
}
