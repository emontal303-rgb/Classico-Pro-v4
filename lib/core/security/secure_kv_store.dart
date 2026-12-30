import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Encrypted key-value vault abstraction over Windows DPAPI / Android Keystore.
///
/// Used for license keys, Ed25519 device proof seeds, short-lived JWTs, and
/// anti-clock-tampering timestamps (never plaintext SharedPreferences).
abstract interface class SecureKvStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class FlutterSecureKvStore implements SecureKvStore {
  FlutterSecureKvStore([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Deterministic in-memory vault for unit/widget tests.
class MemorySecureKvStore implements SecureKvStore {
  final Map<String, String> _data = <String, String>{};

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, String value) async {
    _data[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _data.remove(key);
  }
}

final Provider<SecureKvStore> secureKvStoreProvider = Provider<SecureKvStore>(
  (Ref ref) => FlutterSecureKvStore(),
);
