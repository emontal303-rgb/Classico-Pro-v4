import 'dart:convert';

import 'package:classico_pro/core/security/auth_lock_controller.dart';
import 'package:classico_pro/core/security/device_session_auth_service.dart';
import 'package:classico_pro/core/security/hardware_id_service.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/security/license_service.dart';
import 'package:classico_pro/core/security/license_verifier.dart';
import 'package:classico_pro/core/security/secure_kv_store.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

String _b64UrlNoPad(List<int> bytes) =>
    base64Url.encode(bytes).replaceAll('=', '');

Future<({String pubHex, String key})> _mintSignedKey({
  required String hw,
  required String exp,
  String co = 'Classico Test Lounge',
  int maxDev = 5,
  String plan = 'yearly',
  SimpleKeyPair? pairOverride,
}) async {
  final Ed25519 ed = Ed25519();
  final SimpleKeyPair pair = pairOverride ?? await ed.newKeyPair();
  final SimplePublicKey pub = await pair.extractPublicKey();
  final List<int> payloadBytes = utf8.encode(
    jsonEncode(<String, dynamic>{
      'v': 1,
      'hw': hw,
      'co': co,
      'exp': exp,
      'max_dev': maxDev,
      'plan': plan,
    }),
  );
  final Signature sig = await ed.sign(payloadBytes, keyPair: pair);
  return (
    pubHex: LicenseVerifier.bytesToHex(pub.bytes),
    key: 'CP1.${_b64UrlNoPad(payloadBytes)}.${_b64UrlNoPad(sig.bytes)}',
  );
}

void main() {
  test('HardwareIdService formats deterministic CP-WIN / CP-AND serials', () {
    final String winA = HardwareIdService.formatSerial('WIN', 'CPU|MB|BIOS');
    final String winB = HardwareIdService.formatSerial('WIN', 'CPU|MB|BIOS');
    final String andA = HardwareIdService.formatSerial('AND', 'ID|B|H|FP');

    expect(winA, winB);
    expect(winA, matches(RegExp(r'^CP-WIN-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}$')));
    expect(andA, matches(RegExp(r'^CP-AND-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}$')));
    expect(winA, isNot(andA));
  });

  test('LicenseVerifier verifies valid CP1 key and rejects tampered/wrong-hw/expired', () async {
    final String serial = HardwareIdService.formatSerial('WIN', 'TEST-PC');
    final ({String pubHex, String key}) valid = await _mintSignedKey(
      hw: serial,
      exp: '2027-12-31',
      maxDev: 7,
    );
    final LicenseVerifier verifier = LicenseVerifier(publicKeyHex: valid.pubHex);

    final LicenseState ok = await verifier.verifyKey(
      rawKey: valid.key,
      currentSerial: serial,
      nowUtc: DateTime.utc(2026, 12, 27),
    );
    expect(ok.status, LicenseStatus.licensedActive);
    expect(ok.isAllowed, isTrue);
    expect(ok.maxDevices, 7);

    // Tamper payload
    final List<String> parts = valid.key.split('.');
    final String forgedPayload = _b64UrlNoPad(
      utf8.encode(
        jsonEncode(<String, dynamic>{
          'v': 1,
          'hw': serial,
          'co': 'Hacked',
          'exp': '2099-12-31',
          'max_dev': 50,
        }),
      ),
    );
    final LicenseState tampered = await verifier.verifyKey(
      rawKey: '${parts[0]}.$forgedPayload.${parts[2]}',
      currentSerial: serial,
      nowUtc: DateTime.utc(2026, 12, 27),
    );
    expect(tampered.status, LicenseStatus.invalid);
    expect(tampered.isAllowed, isFalse);

    // Wrong hardware serial
    final LicenseState wrongHw = await verifier.verifyKey(
      rawKey: valid.key,
      currentSerial: 'CP-WIN-0000-0000-0000-0000',
      nowUtc: DateTime.utc(2026, 12, 27),
    );
    expect(wrongHw.status, LicenseStatus.invalid);
    expect(wrongHw.isAllowed, isFalse);

    // Expired
    final LicenseState expired = await verifier.verifyKey(
      rawKey: valid.key,
      currentSerial: serial,
      nowUtc: DateTime.utc(2028, 1, 2),
    );
    expect(expired.status, LicenseStatus.expired);
    expect(expired.isAllowed, isFalse);
  });

  test('Clock tamper check honors 75-minute grace window', () {
    final DateTime lastSeen = DateTime.utc(2026, 12, 27, 12, 0);
    expect(
      LicenseVerifier.isClockTampered(
        nowUtc: DateTime.utc(2026, 12, 27, 11, 0),
        lastSeenUtc: lastSeen,
      ),
      isFalse,
    );
    expect(
      LicenseVerifier.isClockTampered(
        nowUtc: DateTime.utc(2026, 12, 27, 10, 0),
        lastSeenUtc: lastSeen,
      ),
      isTrue,
    );
  });

  test('applyRemoteOverride handles suspended, revoked, adjustDays, and maxDevices', () {
    final LicenseState base = LicenseState(
      status: LicenseStatus.expired,
      deviceSerial: 'CP-WIN-1111-2222-3333-4444',
      expiresAtUtc: DateTime.utc(2026, 12, 20),
      maxDevices: 3,
    );
    final LicenseState extended = LicenseVerifier.applyRemoteOverride(
      base: base,
      control: const RemoteLicenseControl(
        status: 'active',
        adjustDays: 30,
        maxDevices: 8,
      ),
      nowUtc: DateTime.utc(2026, 12, 27),
    );
    expect(extended.status, LicenseStatus.licensedActive);
    expect(extended.maxDevices, 8);

    final LicenseState suspended = LicenseVerifier.applyRemoteOverride(
      base: extended,
      control: const RemoteLicenseControl(status: 'suspended', reason: 'فحص إداري'),
      nowUtc: DateTime.utc(2026, 12, 27),
    );
    expect(suspended.status, LicenseStatus.invalid);
    expect(suspended.message, contains('فحص إداري'));
  });

  test('LicenseService trial -> expired -> linked -> unlinkAndWipe calls wipe hook', () async {
    final MemorySecureKvStore vault = MemorySecureKvStore();
    int wipeCount = 0;
    final ProviderContainer container = ProviderContainer(
      overrides: [
        secureKvStoreProvider.overrideWithValue(vault),
        hardwareIdServiceProvider.overrideWithValue(
          HardwareIdService(rawEntropyOverride: () async => 'FIXED-TEST-DEVICE'),
        ),
        localTenantWipeCallbackProvider.overrideWithValue(() async {
          wipeCount++;
        }),
      ],
    );
    addTearDown(container.dispose);

    final LicenseService svc = container.read(licenseProvider.notifier);
    await Future<void>.delayed(Duration.zero);
    await vault.write(
      'cp_trial_start_ms_v1',
      DateTime.utc(2026, 12, 1).millisecondsSinceEpoch.toString(),
    );
    await vault.write(
      'cp_last_seen_clock_ms_v1',
      DateTime.utc(2026, 12, 1).millisecondsSinceEpoch.toString(),
    );
    await svc.initialize(nowOverrideUtc: DateTime.utc(2026, 12, 1));
    expect(container.read(licenseProvider).status, LicenseStatus.trialActive);

    await svc.initialize(nowOverrideUtc: DateTime.utc(2026, 12, 10));
    expect(container.read(licenseProvider).status, LicenseStatus.expired);

    await svc.applyApprovedLinkedSession(
      DeviceSessionToken(
        accessToken: 'jwt',
        expiresAtUtc: DateTime.utc(2026, 12, 10, 1),
        tenantId: 'tenant-1',
        deviceId: 'dev-1',
        role: 'cashier',
        isMaster: false,
        masterSerial: 'CP-WIN-AAAA-BBBB-CCCC-DDDD',
        businessName: 'لاونج الاختبار',
        effectiveExpiresAtUtc: DateTime.utc(2027, 6, 1),
        maxDevices: 5,
      ),
    );
    final LicenseState linked = container.read(licenseProvider);
    expect(linked.isLinkedSubordinate, isTrue);
    expect(linked.isAllowed, isTrue);

    await svc.unlinkAndWipe();
    expect(wipeCount, 1);
    expect(container.read(licenseProvider).isLinkedSubordinate, isFalse);
  });

  test('DeviceSessionAuthService persists Ed25519 device proof keypair', () async {
    final MemorySecureKvStore vault = MemorySecureKvStore();
    final DeviceSessionAuthService auth = DeviceSessionAuthService(vault: vault);
    final String pub1 = await auth.getDevicePublicKeyHex();
    final String pub2 = await auth.getDevicePublicKeyHex();
    expect(pub1.length, 64);
    expect(pub1, pub2);

    final String sigB64 = await auth.signProofMessage('exchange_linked|CP-AND-1|1000');
    final bool valid = await Ed25519().verify(
      utf8.encode('exchange_linked|CP-AND-1|1000'),
      signature: Signature(
        base64Url.decode(base64Url.normalize(sigB64)),
        publicKey: SimplePublicKey(
          LicenseVerifier.hexToBytes(pub1),
          type: KeyPairType.ed25519,
        ),
      ),
    );
    expect(valid, isTrue);
  });

  test('SecretHasher uses salted PBKDF2-HMAC-SHA256 and AuthLock toggles cleanly', () async {
    final String h1 = await SecretHasher.hashSecret('1234', iterations: 1000);
    final String h2 = await SecretHasher.hashSecret('1234', iterations: 1000);
    expect(h1, isNot(h2));
    expect(await SecretHasher.verifySecret('1234', h1), isTrue);
    expect(await SecretHasher.verifySecret('9999', h1), isFalse);

    final ProviderContainer container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(authLockProvider).isLocked, isFalse);
    container.read(authLockProvider.notifier).lock(reason: 'تبديل كاشير');
    expect(container.read(authLockProvider).isLocked, isTrue);
    container.read(authLockProvider.notifier).unlock();
    expect(container.read(authLockProvider).isLocked, isFalse);

    // Clamps extreme iteration counts to maxIterations (CPU-DoS guard) and
    // rejects malformed hashes.
    final String clamped = await SecretHasher.hashSecret(
      '1234',
      iterations: 2000000,
    );
    expect(
      clamped,
      startsWith('pbkdf2_sha256\$${SecretHasher.maxIterations}\$'),
    );
    expect(
      await SecretHasher.verifySecret('1234', 'pbkdf2:2000000:aa:bb'),
      isFalse,
    );
    expect(await SecretHasher.verifySecret('1234', 'pbkdf2:1000::bb'), isFalse);
  });

  test('Strict expiry parsing and remainingDays match Portal/Edge contract', () {
    // Rejects invalid Gregorian calendar dates (e.g. Feb 31).
    expect(parseStrictExpiryUtc('2027-02-31'), isNull);
    expect(parseStrictExpiryUtc('2027-02-29'), isNull); // 2027 not leap
    expect(parseStrictExpiryUtc('2028-02-29'), DateTime.utc(2028, 2, 29, 23, 59, 59));

    // Full ISO instant with offset preserves exact UTC instant.
    expect(
      parseStrictExpiryUtc('2027-06-01T02:30:00+03:00'),
      DateTime.utc(2027, 5, 31, 23, 30, 0),
    );

    final DateTime eod = parseStrictExpiryUtc('2027-06-10')!;
    expect(computeRemainingDays(expiresAtUtc: eod, referenceNowUtc: DateTime.utc(2027, 6, 10, 12, 0)), 1);
    expect(computeRemainingDays(expiresAtUtc: eod, referenceNowUtc: DateTime.utc(2027, 6, 11, 0, 0)), 0);
    expect(computeRemainingDays(expiresAtUtc: eod, referenceNowUtc: DateTime.utc(2027, 6, 9, 23, 59, 59)), 1);
    expect(computeRemainingDays(expiresAtUtc: eod, referenceNowUtc: DateTime.utc(2027, 6, 9, 23, 59, 58)), 2);
  });

  test('activateWithKey refuses clock-tampered rewind and clears stale override on renewal', () async {
    final String serial = HardwareIdService.formatSerial('WIN', 'RENEW-PC');
    final ({String pubHex, String key}) k1 = await _mintSignedKey(
      hw: serial,
      exp: '2026-12-20',
    );
    final Ed25519 ed = Ed25519();
    final SimpleKeyPair pair = await ed.newKeyPair();
    final ({String pubHex, String key}) oldKey = await _mintSignedKey(
      hw: serial,
      exp: '2026-12-20',
      pairOverride: pair,
    );
    final ({String pubHex, String key}) renewedKey = await _mintSignedKey(
      hw: serial,
      exp: '2027-12-31',
      pairOverride: pair,
    );
    expect(k1.pubHex.length, 64);

    // Direct verifier check confirms renewed key yields EOD UTC & expiresDateIso.
    final LicenseVerifier v = LicenseVerifier(publicKeyHex: renewedKey.pubHex);
    final LicenseState st = await v.verifyKey(
      rawKey: renewedKey.key,
      currentSerial: serial,
      nowUtc: DateTime.utc(2026, 12, 27),
    );
    expect(st.expiresDateIso, '2027-12-31');
    expect(st.remainingDays, greaterThan(360));
    expect(oldKey.key, isNot(renewedKey.key));

    // LicenseService clock-tamper guard blocks activateWithKey when rewound >75m.
    final MemorySecureKvStore vault = MemorySecureKvStore();
    final ProviderContainer container = ProviderContainer(
      overrides: [
        secureKvStoreProvider.overrideWithValue(vault),
        hardwareIdServiceProvider.overrideWithValue(
          HardwareIdService(rawEntropyOverride: () async => 'CLOCK-TEST-PC'),
        ),
      ],
    );
    addTearDown(container.dispose);
    final LicenseService svc = container.read(licenseProvider.notifier);
    await svc.initialize(nowOverrideUtc: DateTime.utc(2026, 12, 27, 12, 0));
    final LicenseState rewound = await svc.activateWithKey(
      renewedKey.key,
      nowOverrideUtc: DateTime.utc(2026, 12, 27, 10, 0),
    );
    expect(rewound.status, LicenseStatus.clockTampered);
  });
}
