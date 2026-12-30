import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Salted PBKDF2-HMAC-SHA256 password / PIN hasher with constant-time verify
/// and iteration bounds (fixes S2-L5 CPU-DoS & empty-digest hazards).
///
/// Format: `pbkdf2_sha256$<iterations>$<salt_b64>$<hash_b64>`
abstract final class SecretHasher {
  static const int defaultIterations = 120000;
  static const int minIterations = 1000;
  static const int maxIterations = 1000000;
  static const int _saltBytes = 16;
  static const int _bits = 256;

  static Future<String> hashSecret(
    String plaintext, {
    int iterations = defaultIterations,
    List<int>? saltOverride,
  }) async {
    final int safeIterations = iterations.clamp(minIterations, maxIterations);
    final List<int> salt = saltOverride ?? _randomSalt(_saltBytes);
    final Pbkdf2 pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: safeIterations,
      bits: _bits,
    );
    final SecretKey key = await pbkdf2.deriveKeyFromPassword(
      password: plaintext,
      nonce: salt,
    );
    final List<int> derived = await key.extractBytes();
    return 'pbkdf2_sha256\$$safeIterations'
        '\$${base64Url.encode(salt)}'
        '\$${base64Url.encode(derived)}';
  }

  static Future<bool> verifySecret(String plaintext, String encoded) async {
    final List<String> parts = encoded.split(r'$');
    if (parts.length != 4 || parts[0] != 'pbkdf2_sha256') {
      return false;
    }
    final int? iterations = int.tryParse(parts[1]);
    if (iterations == null ||
        iterations < minIterations ||
        iterations > maxIterations) {
      return false;
    }
    final List<int> salt;
    final List<int> expected;
    try {
      salt = base64Url.decode(base64Url.normalize(parts[2]));
      expected = base64Url.decode(base64Url.normalize(parts[3]));
    } on FormatException {
      return false;
    }
    if (salt.isEmpty || expected.isEmpty) {
      return false;
    }

    final Pbkdf2 pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: expected.length * 8,
    );
    final SecretKey derivedKey = await pbkdf2.deriveKeyFromPassword(
      password: plaintext,
      nonce: salt,
    );
    final List<int> actual = await derivedKey.extractBytes();
    return _constantTimeEquals(actual, expected);
  }

  static List<int> _randomSalt(int length) {
    final Random rng = Random.secure();
    return List<int>.generate(length, (_) => rng.nextInt(256), growable: false);
  }

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    int diff = 0;
    for (int i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}

/// Session lock state (used for quick cashier PIN handover & manual locking).
class AuthLockState {
  const AuthLockState({
    required this.isLocked,
    this.lockedReason = '',
    this.lockedAtUtc,
  });

  final bool isLocked;
  final String lockedReason;
  final DateTime? lockedAtUtc;
}

class AuthLockController extends Notifier<AuthLockState> {
  @override
  AuthLockState build() => const AuthLockState(isLocked: false);

  void lock({String reason = 'تم قفل الجلسة يدوياً.'}) {
    state = AuthLockState(
      isLocked: true,
      lockedReason: reason,
      lockedAtUtc: DateTime.now().toUtc(),
    );
  }

  void unlock() {
    state = const AuthLockState(isLocked: false);
  }
}

final NotifierProvider<AuthLockController, AuthLockState> authLockProvider =
    NotifierProvider<AuthLockController, AuthLockState>(AuthLockController.new);
