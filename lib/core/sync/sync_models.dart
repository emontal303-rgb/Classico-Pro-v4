/// Status values stored in `sync_outbox.status`.
enum SyncOutboxStatus {
  pending,
  inFlight,
  synced,
  retryWait,
  needsReview;

  String toDb() => switch (this) {
    SyncOutboxStatus.pending => 'pending',
    SyncOutboxStatus.inFlight => 'in_flight',
    SyncOutboxStatus.synced => 'synced',
    SyncOutboxStatus.retryWait => 'retry_wait',
    SyncOutboxStatus.needsReview => 'needs_review',
  };

  static SyncOutboxStatus fromDb(String raw) => switch (raw) {
    'in_flight' => SyncOutboxStatus.inFlight,
    'synced' => SyncOutboxStatus.synced,
    'retry_wait' => SyncOutboxStatus.retryWait,
    'needs_review' => SyncOutboxStatus.needsReview,
    _ => SyncOutboxStatus.pending,
  };
}

enum SyncOperation {
  upsert,
  delete,
  rpc;

  String toDb() => name;

  static SyncOperation fromDb(String raw) => switch (raw) {
    'delete' => SyncOperation.delete,
    'rpc' => SyncOperation.rpc,
    _ => SyncOperation.upsert,
  };
}

/// Result returned by `rpc_push_sync_batch` for one mutation.
enum SyncOpOutcomeKind { applied, duplicate, conflict, error }

class SyncOpOutcome {
  const SyncOpOutcome({
    required this.mutationId,
    required this.kind,
    this.retryable = false,
    this.code,
    this.message,
    this.serverNowUtc,
    this.serverVersion,
    this.serverStatus,
  });

  final String mutationId;
  final SyncOpOutcomeKind kind;
  final bool retryable;
  final String? code;
  final String? message;
  final DateTime? serverNowUtc;
  final int? serverVersion;
  final String? serverStatus;

  factory SyncOpOutcome.fromJson(Map<String, dynamic> json) {
    final String status = (json['status']?.toString() ?? 'error').toLowerCase();
    final SyncOpOutcomeKind kind = switch (status) {
      'applied' => SyncOpOutcomeKind.applied,
      'duplicate' => SyncOpOutcomeKind.duplicate,
      'conflict' => SyncOpOutcomeKind.conflict,
      _ => SyncOpOutcomeKind.error,
    };
    return SyncOpOutcome(
      mutationId: json['mutation_id']?.toString() ?? '',
      kind: kind,
      retryable: json['retryable'] == true,
      code: json['code']?.toString(),
      message: json['message']?.toString(),
      serverNowUtc: json['server_now_utc'] is String
          ? DateTime.tryParse(json['server_now_utc'] as String)?.toUtc()
          : null,
      serverVersion: (json['server_version'] as num?)?.toInt(),
      serverStatus: json['server_status']?.toString(),
    );
  }
}

class SyncBatchResponse {
  const SyncBatchResponse({
    required this.outcomes,
    this.serverNowUtc,
  });

  final List<SyncOpOutcome> outcomes;
  final DateTime? serverNowUtc;
}

class SyncCycleResult {
  const SyncCycleResult({
    this.pushedApplied = 0,
    this.pushedDuplicate = 0,
    this.pushedConflict = 0,
    this.pushedRetry = 0,
    this.pushedDeadLetter = 0,
    this.pulledRows = 0,
    this.skippedBecauseBusy = false,
    this.skippedBecauseOffline = false,
    this.revokedByServer = false,
    this.errorMessage,
  });

  final int pushedApplied;
  final int pushedDuplicate;
  final int pushedConflict;
  final int pushedRetry;
  final int pushedDeadLetter;
  final int pulledRows;
  final bool skippedBecauseBusy;
  final bool skippedBecauseOffline;
  final bool revokedByServer;
  final String? errorMessage;

  int get totalPushed => pushedApplied + pushedDuplicate;
}

class SyncDeadLetterItem {
  const SyncDeadLetterItem({
    required this.mutationId,
    required this.entityType,
    required this.entityId,
    required this.operation,
    required this.retryCount,
    required this.lastError,
    required this.payloadJson,
    required this.createdAtUtc,
  });

  final String mutationId;
  final String entityType;
  final String entityId;
  final String operation;
  final int retryCount;
  final String lastError;
  final String payloadJson;
  final DateTime createdAtUtc;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'mutation_id': mutationId,
    'entity_type': entityType,
    'entity_id': entityId,
    'operation': operation,
    'retry_count': retryCount,
    'last_error': lastError,
    'payload_json': payloadJson,
    'created_at_utc': createdAtUtc.toUtc().toIso8601String(),
  };
}

class SyncStatusSnapshot {
  const SyncStatusSnapshot({
    this.pendingCount = 0,
    this.retryWaitCount = 0,
    this.needsReviewCount = 0,
    this.isSyncing = false,
    this.realtimeConnected = false,
    this.lastSyncedAtUtc,
    this.lastError,
    this.progressDone = 0,
    this.progressTotal = 0,
    this.deadLetterItems = const <SyncDeadLetterItem>[],
  });

  final int pendingCount;
  final int retryWaitCount;
  final int needsReviewCount;
  final bool isSyncing;
  final bool realtimeConnected;
  final DateTime? lastSyncedAtUtc;
  final String? lastError;
  final int progressDone;
  final int progressTotal;
  final List<SyncDeadLetterItem> deadLetterItems;

  int get queuedTotal => pendingCount + retryWaitCount;
  bool get hasIssues => needsReviewCount > 0 || lastError != null;

  double? get progressFraction => progressTotal > 0
      ? (progressDone / progressTotal).clamp(0.0, 1.0)
      : null;

  SyncStatusSnapshot copyWith({
    int? pendingCount,
    int? retryWaitCount,
    int? needsReviewCount,
    bool? isSyncing,
    bool? realtimeConnected,
    DateTime? lastSyncedAtUtc,
    String? lastError,
    bool clearError = false,
    int? progressDone,
    int? progressTotal,
    List<SyncDeadLetterItem>? deadLetterItems,
  }) {
    return SyncStatusSnapshot(
      pendingCount: pendingCount ?? this.pendingCount,
      retryWaitCount: retryWaitCount ?? this.retryWaitCount,
      needsReviewCount: needsReviewCount ?? this.needsReviewCount,
      isSyncing: isSyncing ?? this.isSyncing,
      realtimeConnected: realtimeConnected ?? this.realtimeConnected,
      lastSyncedAtUtc: lastSyncedAtUtc ?? this.lastSyncedAtUtc,
      lastError: clearError ? null : (lastError ?? this.lastError),
      progressDone: progressDone ?? this.progressDone,
      progressTotal: progressTotal ?? this.progressTotal,
      deadLetterItems: deadLetterItems ?? this.deadLetterItems,
    );
  }
}

class SyncException implements Exception {
  const SyncException({
    required this.statusCode,
    required this.message,
    this.isAuthRevoked = false,
    this.isRetryable = true,
  });

  final int statusCode;
  final String message;
  final bool isAuthRevoked;
  final bool isRetryable;

  @override
  String toString() => 'SyncException($statusCode): $message';
}
