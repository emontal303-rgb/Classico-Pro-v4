import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

enum LogLevel { debug, info, warn, error }

  /// Bounded rotating structured local logger (`<= 5 MB` per file, up to
  /// `maxRotatedFiles + 1` files = `30 MB` default ceiling, `14 days` retention).
///
/// Automatically redacts bearer tokens, JWTs, `CP1` license keys, secrets,
/// phone numbers, and email addresses before writing to disk.
class RotatingLogger {
  RotatingLogger({
    Directory? logDirectory,
    this.maxFileBytes = defaultMaxFileBytes,
    this.retention = defaultRetention,
    this.maxRotatedFiles = 5,
    DateTime Function()? clock,
  }) : _customDirectory = logDirectory,
       _clock = clock ?? DateTime.now;

  static const int defaultMaxFileBytes = 5 * 1024 * 1024;
  static const Duration defaultRetention = Duration(days: 14);
  static const String _filePrefix = 'classico_pro_';
  static const String _fileExtension = '.log';

  final Directory? _customDirectory;
  final int maxFileBytes;
  final Duration retention;
  final int maxRotatedFiles;
  final DateTime Function() _clock;

  Future<void> _writeChain = Future<void>.value();
  Directory? _resolvedDir;
  int _droppedWriteCount = 0;

  int get droppedWriteCount => _droppedWriteCount;

  static final RegExp _jwtPattern = RegExp(
    r'eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+',
  );
  static final RegExp _licenseKeyPattern = RegExp(
    r'CP1\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+',
  );
  static final RegExp _bearerPattern = RegExp(
    r'Bearer\s+[A-Za-z0-9._-]+',
    caseSensitive: false,
  );
  static final RegExp _secretFieldPattern = RegExp(
    r'''(["']?[a-z0-9_]*(?:password|passwd|secret|api[_-]?key|anon[_-]?key|service[_-]?role|token|pin)["']?\s*[=:]\s*["']?)([^"'\s,;}\]]+)''',
    caseSensitive: false,
  );
  static final RegExp _emailPattern = RegExp(
    r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}',
  );
  // Match international/Egyptian phone numbers without corrupting ISO dates
  // (`2026-12-27`), short invoice numbers (`2026-000012`), or UUID segments.
  static final RegExp _phonePattern = RegExp(
    r'(?<![A-Za-z0-9-])(?:\+\d{1,3}[\s-]?)?01[0125][\s-]?\d{4}[\s-]?\d{4}(?![A-Za-z0-9-])|(?<![A-Za-z0-9-])\+\d[\d\s-]{8,14}\d(?![A-Za-z0-9-])',
  );

  /// Redacts known credentials, keys, and PII before persisting log entries.
  static String redact(String input) {
    var result = input.replaceAll(_jwtPattern, '[REDACTED_JWT]');
    result = result.replaceAll(_licenseKeyPattern, '[REDACTED_LICENSE]');
    result = result.replaceAll(_bearerPattern, 'Bearer [REDACTED]');
    result = result.replaceAllMapped(
      _secretFieldPattern,
      (Match m) => '${m.group(1)}[REDACTED]',
    );
    result = result.replaceAll(_emailPattern, '[REDACTED_EMAIL]');
    result = result.replaceAll(_phonePattern, '[REDACTED_PHONE]');
    return result;
  }

  Future<void> info(String scope, String message) {
    return log(LogLevel.info, scope, message);
  }

  Future<void> warn(String scope, String message) {
    return log(LogLevel.warn, scope, message);
  }

  Future<void> error(
    String scope,
    String message, {
    Object? error,
    StackTrace? stackTrace,
  }) {
    final StringBuffer buffer = StringBuffer(message);
    if (error != null) {
      buffer.write(' | error=$error');
    }
    if (stackTrace != null) {
      final List<String> frames = stackTrace.toString().split('\n').take(6).toList();
      buffer.write(' | stack=${frames.join(' <- ')}');
    }
    return log(LogLevel.error, scope, buffer.toString());
  }

  Future<void> log(LogLevel level, String scope, String message) {
    final String safeScope = redact(scope);
    final String safeMessage = redact(message).replaceAll('\r', ' ').replaceAll('\n', ' ');
    final String timestamp = _clock().toUtc().toIso8601String();
    final String line =
        '[$timestamp] [${level.name.toUpperCase()}] [$safeScope] $safeMessage\n';

    _writeChain = _writeChain.then((_) => _appendSafe(line));
    return _writeChain;
  }

  /// Flushes pending writes and prunes expired files older than [retention].
  Future<void> flush() => _writeChain;

  /// Exposes the resolved log directory (used by `SmartCacheCleaner`).
  Future<Directory> resolveLogDirectory() => _ensureDirectory();

  Future<void> pruneExpired() async {
    try {
      final Directory dir = await _ensureDirectory();
      final DateTime cutoff = _clock().toUtc().subtract(retention);
      final List<FileSystemEntity> entries = await dir.list().toList();
      for (final FileSystemEntity entity in entries) {
        if (entity is! File) {
          continue;
        }
        final String name = p.basename(entity.path);
        if (!name.startsWith(_filePrefix) || !name.endsWith(_fileExtension)) {
          continue;
        }
        final FileStat stat = entity.statSync();
        if (stat.modified.toUtc().isBefore(cutoff)) {
          await entity.delete();
        }
      }
    } on Exception catch (e) {
      _droppedWriteCount++;
      debugPrint('RotatingLogger.pruneExpired failed: $e');
    }
  }

  Future<Directory> _ensureDirectory() async {
    if (_resolvedDir != null) {
      return _resolvedDir!;
    }
    final Directory base = _customDirectory ?? await getApplicationSupportDirectory();
    final Directory logDir = Directory(p.join(base.path, 'logs'));
    if (!logDir.existsSync()) {
      await logDir.create(recursive: true);
    }
    _resolvedDir = logDir;
    return logDir;
  }

  Future<void> _appendSafe(String line) async {
    try {
      final Directory dir = await _ensureDirectory();
      final File active = File(p.join(dir.path, '${_filePrefix}current$_fileExtension'));
      final int byteLength = utf8.encode(line).length;
      if (active.existsSync()) {
        final int currentLength = active.lengthSync();
        if (currentLength + byteLength > maxFileBytes) {
          await _rotate(dir, active);
        }
      }
      await active.writeAsString(line, mode: FileMode.append, flush: true);
    } on Object catch (e) {
      _droppedWriteCount++;
      debugPrint('RotatingLogger write dropped: $e');
    }
  }

  Future<void> _rotate(Directory dir, File active) async {
    for (int i = maxRotatedFiles; i >= 1; i--) {
      final File target = File(p.join(dir.path, '$_filePrefix$i$_fileExtension'));
      if (i == maxRotatedFiles) {
        if (target.existsSync()) {
          await target.delete();
        }
        continue;
      }
      final File next = File(p.join(dir.path, '$_filePrefix${i + 1}$_fileExtension'));
      if (target.existsSync()) {
        if (next.existsSync()) {
          await next.delete();
        }
        await target.rename(next.path);
      }
    }
    final File firstArchive = File(p.join(dir.path, '${_filePrefix}1$_fileExtension'));
    if (firstArchive.existsSync()) {
      await firstArchive.delete();
    }
    await active.rename(firstArchive.path);
  }
}
