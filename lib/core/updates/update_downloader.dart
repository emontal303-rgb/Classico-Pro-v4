import 'dart:async';
import 'dart:io';

import 'package:classico_pro/core/updates/update_models.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

typedef UpdateProgressCallback = void Function(int downloadedBytes, int totalBytes);

/// Resumable HTTPS downloader with `HTTP Range Resume` and mandatory `SHA-256`
/// integrity verification before exposing the downloaded installer/APK.
class UpdateDownloader {
  UpdateDownloader({
    http.Client? client,
    this.maxDownloadBytes = 500 * 1024 * 1024,
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;
  final int maxDownloadBytes;

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }

  /// Ensures update endpoints strictly use HTTPS (allows localhost HTTP only
  /// when [allowInsecureLocalhost] is explicitly enabled for local tests or
  /// in debug builds).
  static Uri validateUpdateUri(
    String rawUrl, {
    bool allowInsecureLocalhost = false,
  }) {
    final Uri? uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || !uri.hasAuthority) {
      throw const UpdateException('INVALID_URL', 'رابط التحديث غير صالح.');
    }
    if (uri.scheme == 'https') {
      if (!allowInsecureLocalhost && _isPrivateOrLoopbackHost(uri.host)) {
        throw const UpdateException(
          'BLOCKED_HOST',
          'عنوان خادم التحديث الداخلي غير مسموح به.',
        );
      }
      return uri;
    }
    if (allowInsecureLocalhost &&
        uri.scheme == 'http' &&
        (uri.host == '127.0.0.1' || uri.host == 'localhost')) {
      return uri;
    }
    throw const UpdateException(
      'INSECURE_URL',
      'يجب أن يستخدم رابط التحديث بروتوكول HTTPS الآمن.',
    );
  }

  static bool _isPrivateOrLoopbackHost(String rawHost) {
    final String host = rawHost.trim().toLowerCase();
    if (host == 'localhost' || host == '::1' || host == '0.0.0.0') return true;
    final List<String> parts = host.split('.');
    if (parts.length == 4 && parts.every((String p) => int.tryParse(p) != null)) {
      final int a = int.parse(parts[0]);
      final int b = int.parse(parts[1]);
      if (a == 10 || a == 127 || a == 0) return true;
      if (a == 169 && b == 254) return true;
      if (a == 172 && b >= 16 && b <= 31) return true;
      if (a == 192 && b == 168) return true;
    }
    if (host.startsWith('fc') || host.startsWith('fd') || host.startsWith('fe80:')) {
      return true;
    }
    return false;
  }

  /// Computes lowercase hex SHA-256 digest for [file].
  static Future<String> computeFileSha256(File file) async {
    final Digest digest = await sha256.bind(file.openRead()).first;
    return digest.toString().toLowerCase();
  }

  static const int _maxRedirectHops = 5;

  /// Sends a GET request with `followRedirects = false`, validating every
  /// redirect `Location` via [validateUpdateUri] to prevent HTTPS->HTTP
  /// downgrade and SSRF.
  Future<http.StreamedResponse> sendWithValidatedRedirects({
    required Uri initialUri,
    Map<String, String> headers = const <String, String>{},
    bool allowInsecureLocalhost = false,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    Uri current = validateUpdateUri(
      initialUri.toString(),
      allowInsecureLocalhost: allowInsecureLocalhost,
    );
    for (int hop = 0; hop <= _maxRedirectHops; hop++) {
      final http.Request req = http.Request('GET', current)
        ..followRedirects = false;
      req.headers.addAll(headers);
      final http.StreamedResponse resp = await _client.send(req).timeout(timeout);
      final bool isRedirect =
          resp.statusCode == 301 ||
          resp.statusCode == 302 ||
          resp.statusCode == 303 ||
          resp.statusCode == 307 ||
          resp.statusCode == 308;
      if (!isRedirect) return resp;

      final String? loc = resp.headers['location'];
      await resp.stream.drain<void>();
      if (loc == null || loc.trim().isEmpty) {
        throw const UpdateException('INVALID_REDIRECT', 'استجابة إعادة التوجيه غير صالحة.');
      }
      if (hop == _maxRedirectHops) {
        throw const UpdateException('TOO_MANY_REDIRECTS', 'عدد إعادة التوجيهات تجاوز الحد الآمن.');
      }
      final Uri nextUri = current.resolve(loc.trim());
      current = validateUpdateUri(
        nextUri.toString(),
        allowInsecureLocalhost: allowInsecureLocalhost,
      );
    }
    throw const UpdateException('TOO_MANY_REDIRECTS', 'عدد إعادة التوجيهات تجاوز الحد الآمن.');
  }

  /// Downloads [asset] into [targetDir] using a `.part` file for `HTTP Range`
  /// resumption, validates `Content-Range`, verifies `SHA-256`, and atomically
  /// renames into final path.
  Future<File> downloadWithResume({
    required UpdateAsset asset,
    required Directory targetDir,
    required String fallbackFileName,
    UpdateProgressCallback? onProgress,
    bool Function()? isCancelled,
    bool allowInsecureLocalhost = false,
  }) async {
    final Uri uri = validateUpdateUri(
      asset.url,
      allowInsecureLocalhost: allowInsecureLocalhost,
    );
    if (!targetDir.existsSync()) {
      await targetDir.create(recursive: true);
    }

    final String safeName = _sanitizeFileName(asset.fileName ?? fallbackFileName);
    final File finalFile = File(p.join(targetDir.path, safeName));
    final File partFile = File('${finalFile.path}.part');

    if (finalFile.existsSync()) {
      final String existingHash = await computeFileSha256(finalFile);
      if (existingHash == asset.sha256) {
        final int len = finalFile.lengthSync();
        onProgress?.call(len, asset.sizeBytes > 0 ? asset.sizeBytes : len);
        return finalFile;
      }
      await finalFile.delete();
    }

    int existingOffset = partFile.existsSync() ? partFile.lengthSync() : 0;
    if (asset.sizeBytes > 0 && existingOffset > asset.sizeBytes) {
      await partFile.delete();
      existingOffset = 0;
    }

    final Map<String, String> headers = <String, String>{};
    if (existingOffset > 0) {
      headers['Range'] = 'bytes=$existingOffset-';
    }

    http.StreamedResponse resp = await sendWithValidatedRedirects(
      initialUri: uri,
      headers: headers,
      allowInsecureLocalhost: allowInsecureLocalhost,
    );

    if (resp.statusCode == 416) {
      await resp.stream.drain<void>();
      if (isCancelled?.call() ?? false) {
        throw const UpdateException('CANCELLED', 'تم إلغاء تنزيل التحديث.');
      }
      if (partFile.existsSync() &&
          await computeFileSha256(partFile) == asset.sha256) {
        await partFile.rename(finalFile.path);
        final int len = finalFile.lengthSync();
        onProgress?.call(len, asset.sizeBytes > 0 ? asset.sizeBytes : len);
        return finalFile;
      }
      if (partFile.existsSync()) await partFile.delete();
      existingOffset = 0;
      resp = await sendWithValidatedRedirects(
        initialUri: uri,
        allowInsecureLocalhost: allowInsecureLocalhost,
      );
    }

    if (resp.statusCode != 200 && resp.statusCode != 206) {
      await resp.stream.drain<void>();
      throw UpdateException(
        'HTTP_${resp.statusCode}',
        'تعذر تنزيل التحديث (HTTP ${resp.statusCode}).',
      );
    }

    bool appending = false;
    if (resp.statusCode == 206 && existingOffset > 0) {
      final int? rangeStart = _parseContentRangeStart(resp.headers['content-range']);
      if (rangeStart == existingOffset) {
        appending = true;
      } else {
        // Server/proxy returned unexpected Content-Range — restart cleanly from 0.
        await resp.stream.drain<void>();
        if (partFile.existsSync()) await partFile.delete();
        existingOffset = 0;
        resp = await sendWithValidatedRedirects(
          initialUri: uri,
          allowInsecureLocalhost: allowInsecureLocalhost,
        );
        if (resp.statusCode != 200) {
          await resp.stream.drain<void>();
          throw UpdateException(
            'HTTP_${resp.statusCode}',
            'تعذر إعادة تنزيل التحديث (HTTP ${resp.statusCode}).',
          );
        }
      }
    }

    int written = appending ? existingOffset : 0;
    final int? reportedLen = resp.contentLength;
    final int total = asset.sizeBytes > 0
        ? asset.sizeBytes
        : (reportedLen != null && reportedLen >= 0
              ? written + reportedLen
              : 0);

    if (total > maxDownloadBytes) {
      await resp.stream.drain<void>();
      throw const UpdateException(
        'FILE_TOO_LARGE',
        'حجم ملف التحديث يتجاوز الحد الآمن المسموح.',
      );
    }

    final IOSink sink = partFile.openWrite(
      mode: appending ? FileMode.append : FileMode.write,
    );
    try {
      await for (final List<int> chunk in resp.stream) {
        if (isCancelled?.call() ?? false) {
          throw const UpdateException('CANCELLED', 'تم إلغاء تنزيل التحديث.');
        }
        written += chunk.length;
        if (written > maxDownloadBytes) {
          throw const UpdateException(
            'FILE_TOO_LARGE',
            'حجم ملف التحديث يتجاوز الحد الآمن المسموح.',
          );
        }
        sink.add(chunk);
        onProgress?.call(written, total);
      }
      await sink.flush();
    } finally {
      await sink.close();
    }

    final String actualHash = await computeFileSha256(partFile);
    if (actualHash != asset.sha256) {
      if (partFile.existsSync()) {
        await partFile.delete();
      }
      throw const UpdateException(
        'SHA256_MISMATCH',
        'فشل التحقق من سلامة ملف التحديث (بصمة SHA-256 غير مطابقة).',
      );
    }

    if (finalFile.existsSync()) {
      await finalFile.delete();
    }
    await partFile.rename(finalFile.path);
    return finalFile;
  }

  static int? _parseContentRangeStart(String? header) {
    if (header == null) return null;
    final RegExpMatch? m = RegExp(r'^bytes\s+(\d+)-', caseSensitive: false)
        .firstMatch(header.trim());
    return m == null ? null : int.tryParse(m.group(1)!);
  }

  static String _sanitizeFileName(String raw) {
    final String base = p.basename(raw.trim());
    final String clean = base.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    if (clean.isEmpty || clean == '.' || clean == '..') {
      return 'classico_update.bin';
    }
    return clean;
  }
}
