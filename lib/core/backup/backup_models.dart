/// Backup rotation tiers for local GFS (`24h / 30d / 12m`) and cloud
/// private storage (`7d / 4w / 3m`).
enum BackupTier {
  snapshot,
  hourly,
  daily,
  weekly,
  monthly;

  String get folderName => name;
}

class BackupManifest {
  const BackupManifest({
    required this.formatVersion,
    required this.schemaVersion,
    required this.createdAtUtc,
    required this.tier,
    required this.reason,
    required this.encrypted,
    required this.contentHashSha256,
    required this.payloadSha256,
    required this.uncompressedBytes,
    required this.operationalRecordCount,
    this.tenantId,
    this.saltB64,
    this.kdfIterations,
  });

  final int formatVersion;
  final int schemaVersion;
  final DateTime createdAtUtc;
  final BackupTier tier;
  final String reason;
  final bool encrypted;

  /// SHA-256 of the deterministic logical content JSON (hash-gating dedupe).
  final String contentHashSha256;

  /// SHA-256 of the stored binary body (gzip or AES-GCM concatenated bytes).
  final String payloadSha256;
  final int uncompressedBytes;
  final int operationalRecordCount;
  final String? tenantId;
  final String? saltB64;
  final int? kdfIterations;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'format_version': formatVersion,
    'schema_version': schemaVersion,
    'created_at_utc': createdAtUtc.toUtc().toIso8601String(),
    'tier': tier.name,
    'reason': reason,
    'encrypted': encrypted,
    'content_hash_sha256': contentHashSha256,
    'payload_sha256': payloadSha256,
    'uncompressed_bytes': uncompressedBytes,
    'operational_record_count': operationalRecordCount,
    if (tenantId != null) 'tenant_id': tenantId,
    if (saltB64 != null) 'salt_b64': saltB64,
    if (kdfIterations != null) 'kdf_iterations': kdfIterations,
  };

  factory BackupManifest.fromJson(Map<String, dynamic> json) {
    final String rawTier = json['tier']?.toString() ?? 'daily';
    final BackupTier tier = BackupTier.values.firstWhere(
      (BackupTier t) => t.name == rawTier,
      orElse: () => BackupTier.daily,
    );
    return BackupManifest(
      formatVersion: (json['format_version'] as num?)?.toInt() ?? 1,
      schemaVersion: (json['schema_version'] as num?)?.toInt() ?? 1,
      createdAtUtc:
          DateTime.tryParse(json['created_at_utc']?.toString() ?? '')?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      tier: tier,
      reason: json['reason']?.toString() ?? '',
      encrypted: json['encrypted'] == true,
      contentHashSha256: json['content_hash_sha256']?.toString() ?? '',
      payloadSha256: json['payload_sha256']?.toString() ?? '',
      uncompressedBytes: (json['uncompressed_bytes'] as num?)?.toInt() ?? 0,
      operationalRecordCount:
          (json['operational_record_count'] as num?)?.toInt() ?? 0,
      tenantId: json['tenant_id']?.toString(),
      saltB64: json['salt_b64']?.toString(),
      kdfIterations: (json['kdf_iterations'] as num?)?.toInt(),
    );
  }
}

class BackupResult {
  const BackupResult({
    required this.skippedUnchanged,
    this.filePath,
    this.manifest,
    this.compressedBytes = 0,
    this.uncompressedBytes = 0,
    this.prunedCount = 0,
  });

  final bool skippedUnchanged;
  final String? filePath;
  final BackupManifest? manifest;
  final int compressedBytes;
  final int uncompressedBytes;
  final int prunedCount;

  double get compressionSavingsRatio => uncompressedBytes <= 0
      ? 0
      : (1 - (compressedBytes / uncompressedBytes)).clamp(0.0, 1.0);
}

class RestoreResult {
  const RestoreResult({
    required this.restoredRecords,
    required this.manifest,
    this.rollbackSnapshotPath,
  });

  final int restoredRecords;
  final BackupManifest manifest;
  final String? rollbackSnapshotPath;
}

class CloudBackupObject {
  const CloudBackupObject({
    required this.objectKey,
    required this.tier,
    required this.createdAtUtc,
    this.sizeBytes = 0,
  });

  final String objectKey;
  final BackupTier tier;
  final DateTime createdAtUtc;
  final int sizeBytes;
}

class BackupException implements Exception {
  const BackupException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'BackupException($code): $message';
}
