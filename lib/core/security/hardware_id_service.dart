import 'dart:convert';
import 'dart:io' show Platform, Process;

import 'package:classico_pro/core/security/secure_kv_store.dart';
import 'package:crypto/crypto.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

/// Generates a stable, collision-resistant `CP-WIN-XXXX-XXXX-XXXX-XXXX` or
/// `CP-AND-XXXX-XXXX-XXXX-XXXX` hardware serial derived via SHA-256.
///
/// Fixes S2-M2:
/// - Windows uses a single timeout-guarded PowerShell probe with persisted
///   install-UUID fallback (never collapses restricted PCs onto `'UNKNOWN'`).
/// - Android combines a Keystore-persisted install UUID with manufacturer/model
///   so identical phone models & OTA updates never collide or churn serials.
class HardwareIdService {
  HardwareIdService({
    this.vault,
    @visibleForTesting this.rawEntropyOverride,
  });

  static const String _kInstallIdKey = 'cp_install_entropy_uuid_v1';
  static const Duration _probeTimeout = Duration(seconds: 5);

  final SecureKvStore? vault;

  @visibleForTesting
  final Future<String> Function()? rawEntropyOverride;
  String? _cachedSerial;

  Future<String> getDeviceSerial() async {
    final String? cached = _cachedSerial;
    if (cached != null && cached.isNotEmpty) {
      return cached;
    }

    final Future<String> Function()? override = rawEntropyOverride;
    if (override != null) {
      final String raw = await override();
      _cachedSerial = formatSerial(platformPrefix(), raw);
      return _cachedSerial!;
    }

    if (kIsWeb) {
      final String installId = await _getOrCreateInstallEntropy();
      _cachedSerial = formatSerial('WEB', installId);
      return _cachedSerial!;
    }

    if (Platform.isWindows) {
      final String hw = await _probeWindowsHardware();
      final String raw = hw.isNotEmpty ? hw : await _getOrCreateInstallEntropy();
      _cachedSerial = formatSerial('WIN', raw);
      return _cachedSerial!;
    }

    if (Platform.isAndroid) {
      final AndroidDeviceInfo info = await DeviceInfoPlugin().androidInfo;
      final String installId = await _getOrCreateInstallEntropy();
      final String raw = '$installId|${info.manufacturer}|${info.model}';
      _cachedSerial = formatSerial('AND', raw);
      return _cachedSerial!;
    }

    final String installId = await _getOrCreateInstallEntropy();
    _cachedSerial = formatSerial('DEV', '${Platform.localHostname}|$installId');
    return _cachedSerial!;
  }

  Future<String> _probeWindowsHardware() async {
    try {
      final result = await Process.run(
        'powershell',
        <String>[
          '-NoProfile',
          '-NonInteractive',
          '-Command',
          r'$p=(Get-CimInstance Win32_Processor).ProcessorId;'
              r'$b=(Get-CimInstance Win32_BaseBoard).SerialNumber;'
              r'$u=(Get-CimInstance Win32_ComputerSystemProduct).UUID;'
              r'Write-Output "$p|$b|$u"',
        ],
      ).timeout(_probeTimeout);
      final String out = result.stdout.toString().trim();
      final String stripped = out.replaceAll('|', '').trim();
      if (result.exitCode != 0 || stripped.isEmpty) return '';
      return out;
    } on Object catch (e) {
      debugPrint('HardwareIdService Windows probe fallback: $e');
      return '';
    }
  }

  Future<String> _getOrCreateInstallEntropy() async {
    final SecureKvStore? store = vault;
    if (store != null) {
      final String? saved = await store.read(_kInstallIdKey);
      if (saved != null && saved.isNotEmpty) return saved;
      final String generated = const Uuid().v4();
      await store.write(_kInstallIdKey, generated);
      return generated;
    }
    return const Uuid().v4();
  }

  static String platformPrefix() {
    if (kIsWeb) return 'WEB';
    if (Platform.isWindows) return 'WIN';
    if (Platform.isAndroid) return 'AND';
    return 'DEV';
  }

  static String platformKey() {
    if (kIsWeb) return 'web';
    if (Platform.isWindows) return 'windows';
    if (Platform.isAndroid) return 'android';
    if (Platform.isMacOS) return 'macos';
    if (Platform.isLinux) return 'linux';
    return 'windows';
  }

  static String formatSerial(String prefix, String rawEntropy) {
    final String digest = sha256
        .convert(utf8.encode('classico-pro-v4|$prefix|$rawEntropy'))
        .toString()
        .substring(0, 16)
        .toUpperCase();
    return 'CP-$prefix-'
        '${digest.substring(0, 4)}-${digest.substring(4, 8)}-'
        '${digest.substring(8, 12)}-${digest.substring(12, 16)}';
  }

  static String normalize(String raw) =>
      raw.replaceAll(RegExp(r'\s+'), '').toUpperCase();
}

final Provider<HardwareIdService> hardwareIdServiceProvider =
    Provider<HardwareIdService>(
      (Ref ref) => HardwareIdService(vault: ref.watch(secureKvStoreProvider)),
    );
