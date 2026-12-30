import 'package:flutter/foundation.dart';

/// Semantic version (`major.minor.patch`) with optional `v` prefix & `+build`.
@immutable
class SemVer implements Comparable<SemVer> {
  const SemVer(this.major, this.minor, this.patch, [this.build = 0]);

  final int major;
  final int minor;
  final int patch;
  final int build;

  static final RegExp _pattern = RegExp(
    r'^v?(\d+)\.(\d+)\.(\d+)(?:-[0-9A-Za-z.-]+)?(?:\+(\d+))?$',
  );

  static SemVer? tryParse(String raw) {
    final RegExpMatch? m = _pattern.firstMatch(raw.trim());
    if (m == null) return null;
    final int? major = int.tryParse(m.group(1)!);
    final int? minor = int.tryParse(m.group(2)!);
    final int? patch = int.tryParse(m.group(3)!);
    final int build = m.group(4) == null ? 0 : (int.tryParse(m.group(4)!) ?? 0);
    if (major == null || minor == null || patch == null) return null;
    return SemVer(major, minor, patch, build);
  }

  /// Compares `major.minor.patch` only (build metadata ignored per SemVer 2.0
  /// unless both are zero-diff and caller explicitly checks [compareWithBuild]).
  @override
  int compareTo(SemVer other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    return patch.compareTo(other.patch);
  }

  int compareWithBuild(SemVer other) {
    final int base = compareTo(other);
    if (base != 0) return base;
    return build.compareTo(other.build);
  }

  @override
  String toString() => '$major.$minor.$patch';

  @override
  bool operator ==(Object other) =>
      other is SemVer &&
      major == other.major &&
      minor == other.minor &&
      patch == other.patch &&
      build == other.build;

  @override
  int get hashCode => Object.hash(major, minor, patch, build);
}

class UpdateException implements Exception {
  const UpdateException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'UpdateException($code): $message';
}

/// Downloadable release binary metadata from `latest.json`.
@immutable
class UpdateAsset {
  const UpdateAsset({
    required this.url,
    required this.sha256,
    this.sizeBytes = 0,
    this.fileName,
  });

  final String url;
  final String sha256;
  final int sizeBytes;
  final String? fileName;

  static UpdateAsset? tryFromJson(Object? raw) {
    if (raw is! Map<Object?, Object?>) return null;
    final String url = (raw['url'] as String? ?? '').trim();
    final String sha = (raw['sha256'] as String? ?? '').trim().toLowerCase();
    if (url.isEmpty || sha.length != 64 || !RegExp(r'^[0-9a-f]{64}$').hasMatch(sha)) {
      return null;
    }
    final int size = raw['size_bytes'] is num
        ? (raw['size_bytes']! as num).toInt()
        : 0;
    final String? name = (raw['file_name'] as String?)?.trim();
    return UpdateAsset(
      url: url,
      sha256: sha,
      sizeBytes: size < 0 ? 0 : size,
      fileName: (name == null || name.isEmpty) ? null : name,
    );
  }
}

/// Parsed `latest.json` manifest published with GitHub Releases.
@immutable
class UpdateManifest {
  const UpdateManifest({
    required this.version,
    required this.releaseNotes,
    this.minSupportedVersion,
    this.publishedAtUtc,
    this.windowsInstaller,
    this.androidApks = const <String, UpdateAsset>{},
  });

  final SemVer version;
  final SemVer? minSupportedVersion;
  final String releaseNotes;
  final DateTime? publishedAtUtc;
  final UpdateAsset? windowsInstaller;
  final Map<String, UpdateAsset> androidApks;

  static UpdateManifest fromJson(Map<String, Object?> json) {
    final String versionRaw = (json['version'] as String? ?? '').trim();
    final SemVer? version = SemVer.tryParse(versionRaw);
    if (version == null) {
      throw const UpdateException('INVALID_VERSION', 'إصدار التحديث غير صالح.');
    }
    final String minRaw = (json['min_supported_version'] as String? ?? '').trim();
    final SemVer? minVersion = minRaw.isEmpty ? null : SemVer.tryParse(minRaw);

    final Object? publishedRaw = json['published_at'];
    final DateTime? publishedAt = publishedRaw is String
        ? DateTime.tryParse(publishedRaw)?.toUtc()
        : null;

    final UpdateAsset? win = UpdateAsset.tryFromJson(json['windows']);

    final Map<String, UpdateAsset> androidMap = <String, UpdateAsset>{};
    final Object? androidRaw = json['android'];
    if (androidRaw is Map<Object?, Object?>) {
      for (final MapEntry<Object?, Object?> entry in androidRaw.entries) {
        final String key = entry.key.toString().trim();
        final UpdateAsset? asset = UpdateAsset.tryFromJson(entry.value);
        if (key.isNotEmpty && asset != null) {
          androidMap[key] = asset;
        }
      }
    }

    return UpdateManifest(
      version: version,
      minSupportedVersion: minVersion,
      releaseNotes: (json['notes'] as String? ?? '').trim(),
      publishedAtUtc: publishedAt,
      windowsInstaller: win,
      androidApks: Map<String, UpdateAsset>.unmodifiable(androidMap),
    );
  }

  /// Resolves the best Android APK for [supportedAbis] with `universal` fallback
  /// (never sends an incompatible `arm64-v8a` binary to unknown 32-bit hardware).
  UpdateAsset? resolveAndroidAsset(List<String> supportedAbis) {
    for (final String abi in supportedAbis) {
      final UpdateAsset? match = androidApks[abi.trim()];
      if (match != null) return match;
    }
    return androidApks['universal'];
  }
}

enum UpdatePhase {
  idle,
  checking,
  upToDate,
  available,
  downloading,
  verifying,
  readyToInstall,
  deferred,
  installing,
  failed,
}

enum UpdateInstallOutcome {
  launched,
  deferredActiveSessions,
  noAsset,
  failed,
}

@immutable
class UpdateState {
  const UpdateState({
    required this.currentVersion,
    this.phase = UpdatePhase.idle,
    this.manifest,
    this.targetAsset,
    this.isForced = false,
    this.downloadedBytes = 0,
    this.totalBytes = 0,
    this.downloadedFilePath,
    this.lastCheckedAtUtc,
    this.activeSessionsCount = 0,
    this.statusMessage,
    this.errorMessage,
    this.bannerDismissed = false,
  });

  final String currentVersion;
  final UpdatePhase phase;
  final UpdateManifest? manifest;
  final UpdateAsset? targetAsset;
  final bool isForced;
  final int downloadedBytes;
  final int totalBytes;
  final String? downloadedFilePath;
  final DateTime? lastCheckedAtUtc;
  final int activeSessionsCount;
  final String? statusMessage;
  final String? errorMessage;
  final bool bannerDismissed;

  double? get progress {
    if (totalBytes <= 0) return null;
    final double ratio = downloadedBytes / totalBytes;
    if (ratio < 0) return 0;
    if (ratio > 1) return 1;
    return ratio;
  }

  bool get shouldShowBanner {
    if (bannerDismissed && !isForced) return false;
    return switch (phase) {
      UpdatePhase.available ||
      UpdatePhase.downloading ||
      UpdatePhase.verifying ||
      UpdatePhase.readyToInstall ||
      UpdatePhase.installing => true,
      UpdatePhase.failed => isForced,
      UpdatePhase.idle ||
      UpdatePhase.checking ||
      UpdatePhase.upToDate ||
      UpdatePhase.deferred => false,
    };
  }

  UpdateState copyWith({
    String? currentVersion,
    UpdatePhase? phase,
    UpdateManifest? manifest,
    UpdateAsset? targetAsset,
    bool? isForced,
    int? downloadedBytes,
    int? totalBytes,
    String? downloadedFilePath,
    DateTime? lastCheckedAtUtc,
    int? activeSessionsCount,
    String? statusMessage,
    bool clearStatus = false,
    String? errorMessage,
    bool clearError = false,
    bool? bannerDismissed,
  }) => UpdateState(
    currentVersion: currentVersion ?? this.currentVersion,
    phase: phase ?? this.phase,
    manifest: manifest ?? this.manifest,
    targetAsset: targetAsset ?? this.targetAsset,
    isForced: isForced ?? this.isForced,
    downloadedBytes: downloadedBytes ?? this.downloadedBytes,
    totalBytes: totalBytes ?? this.totalBytes,
    downloadedFilePath: downloadedFilePath ?? this.downloadedFilePath,
    lastCheckedAtUtc: lastCheckedAtUtc ?? this.lastCheckedAtUtc,
    activeSessionsCount: activeSessionsCount ?? this.activeSessionsCount,
    statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
    errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    bannerDismissed: bannerDismissed ?? this.bannerDismissed,
  );
}
