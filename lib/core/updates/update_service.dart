import 'dart:convert';
import 'dart:io';

import 'package:classico_pro/core/updates/update_downloader.dart';
import 'package:classico_pro/core/updates/update_models.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:window_manager/window_manager.dart';

enum UpdatePlatformKind { windows, android, other }

typedef PreUpdateSnapshotFn = Future<void> Function(String reason);
typedef ActiveSessionsCounterFn = Future<int> Function();
typedef InstallLauncherFn =
    Future<void> Function(File verifiedFile, UpdatePlatformKind platform);

/// Core GitHub-Releases auto-update engine (`latest.json`, `HTTP Range Resume`,
/// mandatory `SHA-256`, `Pre-Update Snapshot`, and active-session safety).
///
/// Consumes **zero Supabase egress** by reading `latest.json` directly from
/// GitHub Releases.
class UpdateService {
  UpdateService({
    required this.manifestUrl,
    required this.currentVersionProvider,
    required this.targetDirProvider,
    required this.activeSessionsCounter,
    required this.preUpdateSnapshot,
    http.Client? client,
    UpdateDownloader? downloader,
    InstallLauncherFn? installLauncher,
    this.platformOverride,
    Future<List<String>> Function()? androidAbisProvider,
    DateTime Function()? clock,
    this.allowInsecureLocalhost = kDebugMode,
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _downloader = downloader ?? UpdateDownloader(client: client),
       _ownsDownloader = downloader == null,
       _installLauncher = installLauncher ?? defaultInstallLauncher,
       _androidAbisProvider =
           androidAbisProvider ?? (() async => const <String>['arm64-v8a']),
       _clock = clock ?? DateTime.now;

  final String manifestUrl;
  final Future<String> Function() currentVersionProvider;
  final Future<Directory> Function() targetDirProvider;
  final ActiveSessionsCounterFn activeSessionsCounter;
  final PreUpdateSnapshotFn preUpdateSnapshot;
  final http.Client _client;
  final bool _ownsClient;
  final UpdateDownloader _downloader;
  final bool _ownsDownloader;
  final InstallLauncherFn _installLauncher;
  final UpdatePlatformKind? platformOverride;
  final Future<List<String>> Function() _androidAbisProvider;
  final DateTime Function() _clock;
  final bool allowInsecureLocalhost;

  UpdatePlatformKind get platform {
    if (platformOverride != null) return platformOverride!;
    if (Platform.isWindows) return UpdatePlatformKind.windows;
    if (Platform.isAndroid) return UpdatePlatformKind.android;
    return UpdatePlatformKind.other;
  }

  void dispose() {
    if (_ownsDownloader) _downloader.dispose();
    if (_ownsClient) _client.close();
  }

  Future<UpdateState> checkForUpdate({UpdateState? previous}) async {
    final String currentRaw = await currentVersionProvider();
    final SemVer current = SemVer.tryParse(currentRaw) ?? const SemVer(0, 1, 0);
    final DateTime checkedAt = _clock().toUtc();

    if (manifestUrl.trim().isEmpty) {
      return (previous ?? UpdateState(currentVersion: currentRaw)).copyWith(
        currentVersion: currentRaw,
        phase: UpdatePhase.upToDate,
        lastCheckedAtUtc: checkedAt,
        clearError: true,
        statusMessage: 'رابط التحديثات غير مُعد بعد لهذا الإصدار.',
      );
    }

    final Uri uri = UpdateDownloader.validateUpdateUri(
      manifestUrl,
      allowInsecureLocalhost: allowInsecureLocalhost,
    );
    final http.StreamedResponse streamed = await _downloader
        .sendWithValidatedRedirects(
          initialUri: uri,
          headers: const <String, String>{'Accept': 'application/json'},
          allowInsecureLocalhost: allowInsecureLocalhost,
          timeout: const Duration(seconds: 20),
        );
    final List<int> bodyBytes = await streamed.stream.toBytes();

    if (streamed.statusCode != 200) {
      throw UpdateException(
        'MANIFEST_HTTP_${streamed.statusCode}',
        'تعذر التحقق من التحديثات (HTTP ${streamed.statusCode}).',
      );
    }

    // Strip optional UTF-8 BOM (PowerShell 5.1 compatibility).
    String rawJson = utf8.decode(bodyBytes);
    if (rawJson.startsWith('\uFEFF')) {
      rawJson = rawJson.substring(1);
    }
    final Object? decoded = jsonDecode(rawJson);
    if (decoded is! Map<Object?, Object?>) {
      throw const UpdateException(
        'INVALID_MANIFEST',
        'ملف بيانات التحديث غير صالح.',
      );
    }
    final Map<String, Object?> jsonMap = <String, Object?>{
      for (final MapEntry<Object?, Object?> e in decoded.entries)
        e.key.toString(): e.value,
    };
    final UpdateManifest manifest = UpdateManifest.fromJson(jsonMap);
    final UpdateAsset? asset = await _resolveAssetForCurrentPlatform(manifest);
    final bool isForced =
        manifest.minSupportedVersion != null &&
        current.compareTo(manifest.minSupportedVersion!) < 0;
    final bool hasNewer =
        manifest.version.compareTo(current) > 0 && asset != null;

    if (isForced && asset == null) {
      return UpdateState(
        currentVersion: currentRaw,
        phase: UpdatePhase.failed,
        manifest: manifest,
        isForced: true,
        lastCheckedAtUtc: checkedAt,
        errorMessage: 'يتطلب هذا الإصدار تحديثاً إلزامياً لكن ملف المنصة غير متاح بعد.',
      );
    }

    if (!hasNewer) {
      return UpdateState(
        currentVersion: currentRaw,
        phase: UpdatePhase.upToDate,
        manifest: manifest,
        lastCheckedAtUtc: checkedAt,
        statusMessage: 'أنت تستخدم أحدث إصدار ($currentRaw).',
      );
    }

    final int activeSessions = await activeSessionsCounter();
    return UpdateState(
      currentVersion: currentRaw,
      phase: UpdatePhase.available,
      manifest: manifest,
      targetAsset: asset,
      isForced: isForced,
      totalBytes: asset.sizeBytes,
      lastCheckedAtUtc: checkedAt,
      activeSessionsCount: activeSessions,
      statusMessage: isForced
          ? 'يتوفر تحديث أمني إلزامي ${manifest.version}.'
          : 'يتوفر تحديث جديد ${manifest.version}.',
    );
  }

  Future<File> downloadUpdate({
    required UpdateManifest manifest,
    required UpdateAsset asset,
    UpdateProgressCallback? onProgress,
    bool Function()? isCancelled,
  }) async {
    final Directory dir = await targetDirProvider();
    final String fallbackName = platform == UpdatePlatformKind.windows
        ? 'Classico-Pro-Setup-${manifest.version}.exe'
        : 'Classico-Pro-${manifest.version}.apk';
    return _downloader.downloadWithResume(
      asset: asset,
      targetDir: dir,
      fallbackFileName: fallbackName,
      onProgress: onProgress,
      isCancelled: isCancelled,
      allowInsecureLocalhost: allowInsecureLocalhost,
    );
  }

  /// Launches the verified installer/APK safely:
  /// 1. Refuses to interrupt running PlayStation sessions unless [forceWhileActive].
  /// 2. Re-verifies `SHA-256` immediately prior to launching.
  /// 3. Captures a mandatory `Pre-Update Snapshot` via [preUpdateSnapshot].
  Future<UpdateInstallOutcome> installVerifiedUpdate({
    required UpdateManifest manifest,
    required UpdateAsset asset,
    required File file,
    bool forceWhileActive = false,
  }) async {
    if (!file.existsSync()) {
      throw const UpdateException('FILE_MISSING', 'ملف التحديث غير موجود.');
    }
    final int activeSessions = await activeSessionsCounter();
    if (activeSessions > 0 && !forceWhileActive) {
      return UpdateInstallOutcome.deferredActiveSessions;
    }

    final String hash = await UpdateDownloader.computeFileSha256(file);
    if (hash != asset.sha256) {
      await file.delete();
      throw const UpdateException(
        'SHA256_MISMATCH',
        'ملف التحديث تغيّر أو تالف — أعد التنزيل.',
      );
    }

    await preUpdateSnapshot('pre_update_v${manifest.version}');
    await _installLauncher(file, platform);
    return UpdateInstallOutcome.launched;
  }

  Future<UpdateAsset?> _resolveAssetForCurrentPlatform(
    UpdateManifest manifest,
  ) async {
    return switch (platform) {
      UpdatePlatformKind.windows => manifest.windowsInstaller,
      UpdatePlatformKind.android => manifest.resolveAndroidAsset(
        await _androidAbisProvider(),
      ),
      UpdatePlatformKind.other => null,
    };
  }

  static Future<void> defaultInstallLauncher(
    File verifiedFile,
    UpdatePlatformKind platform,
  ) async {
    if (platform == UpdatePlatformKind.windows) {
      // Allow Restart Manager / Inno Setup WM_CLOSE without modal confirm prompt!
      try {
        await windowManager.setPreventClose(false);
      } on Object {
        // Headless or test hosts do not implement window_manager.
      }
      await Process.start(
        verifiedFile.path,
        const <String>[
          '/SILENT',
          '/CLOSEAPPLICATIONS',
          '/RESTARTAPPLICATIONS',
        ],
        mode: ProcessStartMode.detached,
      );
      return;
    }
    if (platform == UpdatePlatformKind.android) {
      final OpenResult result = await OpenFilex.open(
        verifiedFile.path,
        type: 'application/vnd.android.package-archive',
      );
      if (result.type != ResultType.done) {
        throw UpdateException(
          'ANDROID_INSTALL_FAILED',
          'تعذر فتح مثبّت Android: ${result.message}',
        );
      }
      return;
    }
    throw const UpdateException(
      'UNSUPPORTED_PLATFORM',
      'التثبيت التلقائي غير مدعوم على هذه المنصة.',
    );
  }
}
