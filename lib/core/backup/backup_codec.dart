import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:classico_pro/core/backup/backup_models.dart';
import 'package:crypto/crypto.dart' as hash_lib;
import 'package:cryptography/cryptography.dart';

/// Binary codec for Classico Pro `.cbk.gz` backup archives.
///
/// Format:
/// - Magic bytes: `CPBK` (4 bytes)
/// - Header length: big-endian uint32 (4 bytes)
/// - Header JSON (`BackupManifest` UTF-8 bytes)
/// - Payload body:
///   - When `encrypted == false`: `gzip(utf8(jsonData))`
///   - When `encrypted == true`: `AES-256-GCM(gzip(utf8(jsonData))).concatenation()`
///     with key derived via `PBKDF2-HMAC-SHA256` (random 16-byte salt).
///
/// Heavy compression & hashing run inside `Isolate.run` so the UI never freezes.
abstract final class BackupCodec {
  static const List<int> magic = <int>[0x43, 0x50, 0x42, 0x4B]; // 'CPBK'
  static const int formatVersion = 1;
  static const int defaultKdfIterations = 120000;

  static String sha256Hex(List<int> bytes) =>
      hash_lib.sha256.convert(bytes).toString();

  static Future<({Uint8List bytes, BackupManifest manifest})> encodeArchive({
    required Map<String, List<Map<String, Object?>>> tables,
    required int schemaVersion,
    required BackupTier tier,
    required String reason,
    required int operationalRecordCount,
    String? tenantId,
    String? passphrase,
    DateTime? createdAtUtc,
    int kdfIterations = defaultKdfIterations,
  }) async {
    final DateTime timestamp = (createdAtUtc ?? DateTime.now()).toUtc();
    final ({String contentHash, Uint8List gzipped, int plainLength}) prepared =
        await Isolate.run(() {
          final String jsonText = jsonEncode(tables);
          final Uint8List plainBytes = Uint8List.fromList(utf8.encode(jsonText));
          final String cHash = hash_lib.sha256.convert(plainBytes).toString();
          final Uint8List gzBytes = Uint8List.fromList(
            gzip.encode(plainBytes),
          );
          return (
            contentHash: cHash,
            gzipped: gzBytes,
            plainLength: plainBytes.length,
          );
        });

    final bool shouldEncrypt = passphrase != null && passphrase.isNotEmpty;
    Uint8List bodyBytes = prepared.gzipped;
    String? saltB64;
    int? usedIterations;

    if (shouldEncrypt) {
      final List<int> salt = _randomBytes(16);
      saltB64 = base64Url.encode(salt);
      usedIterations = kdfIterations;
      final SecretKey key = await _deriveKey(
        passphrase,
        salt,
        usedIterations,
      );
      final AesGcm cipher = AesGcm.with256bits();
      final SecretBox box = await cipher.encrypt(
        prepared.gzipped,
        secretKey: key,
      );
      bodyBytes = Uint8List.fromList(box.concatenation());
    }

    final BackupManifest manifest = BackupManifest(
      formatVersion: formatVersion,
      schemaVersion: schemaVersion,
      createdAtUtc: timestamp,
      tier: tier,
      reason: reason,
      encrypted: shouldEncrypt,
      contentHashSha256: prepared.contentHash,
      payloadSha256: sha256Hex(bodyBytes),
      uncompressedBytes: prepared.plainLength,
      operationalRecordCount: operationalRecordCount,
      tenantId: tenantId,
      saltB64: saltB64,
      kdfIterations: usedIterations,
    );

    final Uint8List headerBytes = Uint8List.fromList(
      utf8.encode(jsonEncode(manifest.toJson())),
    );
    final BytesBuilder builder = BytesBuilder(copy: false)
      ..add(magic)
      ..add(_uint32Be(headerBytes.length))
      ..add(headerBytes)
      ..add(bodyBytes);

    return (bytes: builder.toBytes(), manifest: manifest);
  }

  /// Reads and validates the header & payload SHA-256 without decrypting yet.
  static ({BackupManifest manifest, Uint8List body}) parseHeaderAndVerifyHash(
    Uint8List archiveBytes,
  ) {
    if (archiveBytes.length < 8 ||
        archiveBytes[0] != magic[0] ||
        archiveBytes[1] != magic[1] ||
        archiveBytes[2] != magic[2] ||
        archiveBytes[3] != magic[3]) {
      throw const BackupException(
        'INVALID_MAGIC',
        'ملف النسخة الاحتياطية غير صالح أو تالف.',
      );
    }

    final int headerLen = ByteData.sublistView(archiveBytes, 4, 8).getUint32(0);
    if (headerLen <= 0 || 8 + headerLen > archiveBytes.length) {
      throw const BackupException(
        'INVALID_HEADER',
        'ترويسة النسخة الاحتياطية غير صالحة.',
      );
    }

    final BackupManifest manifest;
    try {
      final String headerStr = utf8.decode(
        Uint8List.sublistView(archiveBytes, 8, 8 + headerLen),
      );
      final Object? decoded = jsonDecode(headerStr);
      if (decoded is! Map) {
        throw const FormatException('Header must be a JSON object');
      }
      manifest = BackupManifest.fromJson(Map<String, dynamic>.from(decoded));
    } on Object {
      throw const BackupException(
        'CORRUPT_HEADER',
        'تعذر قراءة بيانات تعريف النسخة الاحتياطية.',
      );
    }

    final Uint8List body = Uint8List.sublistView(archiveBytes, 8 + headerLen);
    final String actualPayloadHash = sha256Hex(body);
    if (actualPayloadHash != manifest.payloadSha256) {
      throw const BackupException(
        'CHECKSUM_MISMATCH',
        'بصمة التحقق SHA-256 لا تطابق ملف النسخة — قد يكون الملف تالفاً أو معدّلاً.',
      );
    }

    return (manifest: manifest, body: body);
  }

  /// Fully validates checksum, optional AES-256-GCM MAC, gzip decompression,
  /// and content SHA-256 integrity, returning decoded table rows.
  static Future<({
    BackupManifest manifest,
    Map<String, List<Map<String, Object?>>> tables,
  })> decodeArchive(
    Uint8List archiveBytes, {
    String? passphrase,
  }) async {
    final ({BackupManifest manifest, Uint8List body}) parsed =
        parseHeaderAndVerifyHash(archiveBytes);
    final BackupManifest manifest = parsed.manifest;

    Uint8List gzipped = parsed.body;
    if (manifest.encrypted) {
      if (passphrase == null || passphrase.isEmpty) {
        throw const BackupException(
          'PASSPHRASE_REQUIRED',
          'النسخة مشفّرة بـ AES-256-GCM — يلزم إدخال كلمة المرور.',
        );
      }
      if (manifest.saltB64 == null || manifest.kdfIterations == null) {
        throw const BackupException(
          'CORRUPT_KDF_META',
          'بيانات التشفير مفقودة داخل النسخة.',
        );
      }
      final List<int> salt = base64Url.decode(
        base64Url.normalize(manifest.saltB64!),
      );
      final SecretKey key = await _deriveKey(
        passphrase,
        salt,
        manifest.kdfIterations!,
      );
      try {
        final AesGcm cipher = AesGcm.with256bits();
        final SecretBox box = SecretBox.fromConcatenation(
          parsed.body,
          nonceLength: AesGcm.defaultNonceLength,
          macLength: 16,
        );
        final List<int> clear = await cipher.decrypt(box, secretKey: key);
        gzipped = Uint8List.fromList(clear);
      } on Object {
        throw const BackupException(
          'DECRYPT_FAILED',
          'كلمة المرور خاطئة أو بيانات التشفير تالفة.',
        );
      }
    }

    final ({
      String contentHash,
      Map<String, List<Map<String, Object?>>> tables,
    }) decoded = await Isolate.run(() {
      final List<int> plainBytes = gzip.decode(gzipped);
      final String cHash = hash_lib.sha256.convert(plainBytes).toString();
      final Object? raw = jsonDecode(utf8.decode(plainBytes));
      if (raw is! Map) {
        throw const FormatException('Backup payload must be a map');
      }
      final Map<String, List<Map<String, Object?>>> out =
          <String, List<Map<String, Object?>>>{};
      for (final MapEntry<dynamic, dynamic> entry in raw.entries) {
        final String key = entry.key.toString();
        final Object? val = entry.value;
        if (val is List) {
          out[key] = val
              .whereType<Map<dynamic, dynamic>>()
              .map(
                (Map<dynamic, dynamic> r) => Map<String, Object?>.from(r),
              )
              .toList(growable: false);
        }
      }
      return (contentHash: cHash, tables: out);
    });

    if (decoded.contentHash != manifest.contentHashSha256) {
      throw const BackupException(
        'CONTENT_HASH_MISMATCH',
        'بصمة المحتوى الداخلي للنسخة لا تطابق البيان الأصلي.',
      );
    }

    return (manifest: manifest, tables: decoded.tables);
  }

  static Future<SecretKey> _deriveKey(
    String passphrase,
    List<int> salt,
    int iterations,
  ) {
    final Pbkdf2 kdf = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations.clamp(1000, 1000000),
      bits: 256,
    );
    return kdf.deriveKeyFromPassword(password: passphrase, nonce: salt);
  }

  static Uint8List _uint32Be(int value) {
    final ByteData data = ByteData(4)..setUint32(0, value);
    return data.buffer.asUint8List();
  }

  static List<int> _randomBytes(int length) {
    final Random rng = Random.secure();
    return List<int>.generate(length, (_) => rng.nextInt(256), growable: false);
  }
}
