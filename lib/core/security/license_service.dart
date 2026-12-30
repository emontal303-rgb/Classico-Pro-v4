import 'dart:async';

import 'package:classico_pro/core/config/app_config.dart';
import 'package:classico_pro/core/security/device_session_auth_service.dart';
import 'package:classico_pro/core/security/hardware_id_service.dart';
import 'package:classico_pro/core/security/license_cloud_refresher.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/security/license_state_storage.dart';
import 'package:classico_pro/core/security/license_verifier.dart';
import 'package:classico_pro/core/security/secure_kv_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Optional callback invoked when a subordinate device unlinks so local DB
/// data is wiped strictly to prevent cross-tenant leakage.
typedef LocalTenantWipeCallback = Future<void> Function();

final Provider<LocalTenantWipeCallback?> localTenantWipeCallbackProvider =
    Provider<LocalTenantWipeCallback?>((Ref ref) => null);

/// Riverpod v3 `Notifier` managing Classico Pro licensing (`CP1` Ed25519 keys,
/// 7-day trial, server-clock sync, renewal-safe overrides, anti-clock-tampering,
/// generation-guarded refreshes, and subordinate unlink/wipe).
class LicenseService extends Notifier<LicenseState> {
  final LicenseVerifier _verifier = const LicenseVerifier();
  bool _isRefreshing = false;
  bool _rerunRequested = false;
  int _generation = 0;

  LicenseStateStorage get _storage =>
      LicenseStateStorage(ref.read(secureKvStoreProvider));

  @override
  LicenseState build() {
    Future<void>.microtask(initialize);
    return const LicenseState(
      status: LicenseStatus.trialActive,
      deviceSerial: '...',
      isHydrating: true,
    );
  }

  Future<void> initialize({DateTime? nowOverrideUtc}) async {
    if (_isRefreshing) {
      _rerunRequested = true;
      return;
    }
    _isRefreshing = true;
    final int gen = ++_generation;
    String serial = state.deviceSerial;

    try {
      final LicenseStateStorage storage = _storage;
      serial = await ref.read(hardwareIdServiceProvider).getDeviceSerial();
      if (!ref.mounted || gen != _generation) return;

      // Sync authoritative server time when online (recovers CMOS battery resets).
      DateTime? serverNow;
      if (nowOverrideUtc == null && AppConfig.isCloudConfigured) {
        try {
          serverNow = await ref
              .read(deviceSessionAuthProvider)
              .fetchServerNowUtc();
          if (serverNow != null) {
            await storage.setAuthoritativeServerClockUtc(serverNow);
          }
        } on Object {
          // Offline — fall back to offset-adjusted local clock + tamper check.
        }
      }

      final DateTime nowUtc =
          serverNow ??
          await storage.readEffectiveNowUtc(overrideUtc: nowOverrideUtc);
      final DateTime? lastSeenUtc = await storage.readLastSeenClockUtc();

      if (serverNow == null &&
          LicenseVerifier.isClockTampered(
            nowUtc: nowUtc,
            lastSeenUtc: lastSeenUtc,
          )) {
        state = LicenseState(
          status: LicenseStatus.clockTampered,
          deviceSerial: serial,
          referenceNowUtc: nowUtc,
          message:
              'تم اكتشاف إرجاع في تاريخ الجهاز. يرجى ضبط الوقت الصحيح أو الاتصال بالإنترنت للتحقق.',
        );
        return;
      }
      await storage.advanceLastSeenClockUtc(nowUtc);

      final RemoteLicenseControl? cachedCtrl = await storage
          .readRemoteControl();

      // 1. Saved Ed25519 master license key (100% instant offline check).
      final String? savedKey = await storage.readLicenseKey();
      if (savedKey != null && savedKey.isNotEmpty) {
        final String savedHash = LicenseStateStorage.hashKey(savedKey);
        final LicenseState verified = await _verifier.verifyKey(
          rawKey: savedKey,
          currentSerial: serial,
          nowUtc: nowUtc,
        );
        final RemoteLicenseControl? scopedCtrl =
            LicenseCloudRefresher.scopeControlForKey(cachedCtrl, savedHash);
        if (!ref.mounted || gen != _generation) return;
        state = LicenseVerifier.applyRemoteOverride(
          base: verified,
          control: scopedCtrl,
          nowUtc: nowUtc,
        );
        if (AppConfig.isCloudConfigured && verified.isAllowed) {
          unawaited(
            _refreshMasterSession(
              gen,
              serial,
              savedKey,
              savedHash,
              verified,
              nowUtc,
            ),
          );
        }
        return;
      }

      // 2. Cached inherited subordinate license (zero flash of Owner UI).
      final LicenseState? cachedInherited = await storage.readCachedInherited(
        serial,
        nowUtc,
      );
      if (cachedInherited != null) {
        if (!ref.mounted || gen != _generation) return;
        state = LicenseVerifier.applyRemoteOverride(
          base: cachedInherited,
          control: cachedCtrl,
          nowUtc: nowUtc,
        );
        if (AppConfig.isCloudConfigured) {
          unawaited(_refreshLinkedSession(gen, serial, nowUtc));
        }
        return;
      }

      // 3. Fallback: 7-day offline trial on first install.
      final DateTime trialStartUtc = await storage.readOrInitTrialStartUtc(
        nowUtc,
      );
      final DateTime trialEndUtc = trialStartUtc.add(
        const Duration(days: AppConfig.trialDays),
      );
      final LicenseState trialState = nowUtc.isBefore(trialEndUtc)
          ? LicenseState(
              status: LicenseStatus.trialActive,
              deviceSerial: serial,
              expiresAtUtc: trialEndUtc,
              referenceNowUtc: nowUtc,
              plan: 'trial',
              message: 'نسخة تجريبية نشطة (7 أيام).',
            )
          : LicenseState(
              status: LicenseStatus.expired,
              deviceSerial: serial,
              expiresAtUtc: trialEndUtc,
              referenceNowUtc: nowUtc,
              plan: 'trial',
              message: 'انتهت الفترة التجريبية. يرجى إدخال مفتاح تفعيل \u2066CP1\u2069.',
            );

      if (!ref.mounted || gen != _generation) return;
      state = LicenseVerifier.applyRemoteOverride(
        base: trialState,
        control: cachedCtrl,
        nowUtc: nowUtc,
      );
    } on Object {
      // Fail closed on unexpected vault/hardware errors (never stay hydrating!).
      if (ref.mounted && gen == _generation) {
        state = LicenseState(
          status: LicenseStatus.invalid,
          deviceSerial: serial,
          message: 'تعذّر قراءة حالة الترخيص بأمان. يرجى إعادة المحاولة.',
        );
      }
    } finally {
      _isRefreshing = false;
      if (_rerunRequested && ref.mounted) {
        _rerunRequested = false;
        unawaited(initialize(nowOverrideUtc: nowOverrideUtc));
      }
    }
  }

  /// Validates and persists a `CP1.<payload>.<signature>` key locally.
  /// Fixes S2-C4 (renewal clears stale expiry override for a *different* key)
  /// and S2-C5 (never allows rewinding last-seen clock on tampered devices).
  Future<LicenseState> activateWithKey(
    String rawKey, {
    DateTime? nowOverrideUtc,
  }) async {
    final LicenseStateStorage storage = _storage;
    final String serial = state.deviceSerial == '...'
        ? await ref.read(hardwareIdServiceProvider).getDeviceSerial()
        : state.deviceSerial;
    final DateTime nowUtc = await storage.readEffectiveNowUtc(
      overrideUtc: nowOverrideUtc,
    );
    final DateTime? lastSeenUtc = await storage.readLastSeenClockUtc();

    if (LicenseVerifier.isClockTampered(
      nowUtc: nowUtc,
      lastSeenUtc: lastSeenUtc,
    )) {
      return LicenseState(
        status: LicenseStatus.clockTampered,
        deviceSerial: serial,
        referenceNowUtc: nowUtc,
        message:
            'تم اكتشاف إرجاع في تاريخ الجهاز. اضبط الوقت أو اتصل بالإنترنت أولاً.',
      );
    }

    final LicenseState verified = await _verifier.verifyKey(
      rawKey: rawKey,
      currentSerial: serial,
      nowUtc: nowUtc,
    );
    if (!verified.isAllowed) {
      return verified;
    }

    final String trimmed = rawKey.trim();
    final String newHash = LicenseStateStorage.hashKey(trimmed);
    final RemoteLicenseControl? existingCtrl = await storage
        .readRemoteControl();

    // Preserve owner suspension/revocation until server explicitly clears it.
    if (existingCtrl != null &&
        (existingCtrl.status == 'suspended' ||
            existingCtrl.status == 'revoked')) {
      return LicenseVerifier.applyRemoteOverride(
        base: verified,
        control: existingCtrl,
        nowUtc: nowUtc,
      );
    }

    // If renewing with a different valid key, clear stale expiry overrides.
    if (existingCtrl != null && existingCtrl.keyHash != newHash) {
      await storage.clearRemoteControl();
    }

    final int gen = ++_generation;
    await storage.writeLicenseKey(trimmed);
    await storage.clearInheritedSession();
    await storage.advanceLastSeenClockUtc(nowUtc);
    if (ref.mounted) {
      state = verified;
    }
    if (AppConfig.isCloudConfigured) {
      unawaited(
        _refreshMasterSession(gen, serial, trimmed, newHash, verified, nowUtc),
      );
    }
    return verified;
  }

  /// Saves inherited session metadata immediately after approving a link request
  /// and refreshes permissions/remote status without dropping concurrent runs.
  Future<void> applyApprovedLinkedSession(DeviceSessionToken session) async {
    final LicenseStateStorage storage = _storage;
    await storage.deleteLicenseKey();
    await storage.clearRemoteControl();
    await storage.writeInheritedSession(session);
    if (session.serverNowUtc != null) {
      await storage.setAuthoritativeServerClockUtc(session.serverNowUtc!);
    }
    await initialize();
  }

  /// Releases the server seat (best-effort), clears local keys, runs the
  /// mandatory tenant DB wipe hook, and re-initializes cleanly.
  Future<void> unlinkAndWipe() async {
    ++_generation;
    final LicenseStateStorage storage = _storage;
    final DeviceSessionAuthService auth = ref.read(deviceSessionAuthProvider);
    if (AppConfig.isCloudConfigured && state.isLinkedSubordinate) {
      try {
        await auth.revokeSelfOnServer();
      } on Object {
        // Proceed with local wipe even when offline so zero tenant data leaks.
      }
    }
    await storage.clearInheritedSession();
    await storage.clearRemoteControl();
    await auth.clearSession();
    final LocalTenantWipeCallback? wipe = ref.read(
      localTenantWipeCallbackProvider,
    );
    if (wipe != null) {
      await wipe();
    }
    await initialize();
  }

  Future<void> _refreshMasterSession(
    int gen,
    String serial,
    String licenseKey,
    String keyHash,
    LicenseState verified,
    DateTime nowUtc,
  ) async {
    final LicenseState? updated =
        await LicenseCloudRefresher.refreshMasterSession(
          auth: ref.read(deviceSessionAuthProvider),
          storage: _storage,
          isCurrent: () => ref.mounted && gen == _generation,
          serial: serial,
          licenseKey: licenseKey,
          keyHash: keyHash,
          verified: verified,
          nowUtc: nowUtc,
        );
    if (updated != null && ref.mounted && gen == _generation) {
      state = updated;
    }
  }

  Future<void> _refreshLinkedSession(
    int gen,
    String serial,
    DateTime nowUtc,
  ) async {
    final LicenseState? updated =
        await LicenseCloudRefresher.refreshLinkedSession(
          auth: ref.read(deviceSessionAuthProvider),
          storage: _storage,
          isCurrent: () => ref.mounted && gen == _generation,
          serial: serial,
          nowUtc: nowUtc,
        );
    if (updated != null && ref.mounted && gen == _generation) {
      state = updated;
    }
  }
}

final NotifierProvider<LicenseService, LicenseState> licenseProvider =
    NotifierProvider<LicenseService, LicenseState>(LicenseService.new);
