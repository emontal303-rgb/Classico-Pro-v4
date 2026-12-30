import 'dart:convert';
import 'dart:math';

import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/sync/sync_models.dart';
import 'package:classico_pro/core/sync/sync_outbox_store.dart';
import 'package:classico_pro/core/sync/sync_queue_engine.dart';
import 'package:classico_pro/core/sync/sync_remote_transport.dart';
import 'package:classico_pro/core/sync/sync_table_catalog.dart';
import 'package:classico_pro/core/sync/tenant_realtime_client.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeSyncRemote implements SyncRemoteTransport {
  final List<List<Map<String, dynamic>>> pushedBatches =
      <List<Map<String, dynamic>>>[];
  final List<String> pulledSelects = <String>[];
  final Map<String, List<Map<String, dynamic>>> serverTables =
      <String, List<Map<String, dynamic>>>{};

  Future<SyncBatchResponse> Function(List<Map<String, dynamic>> ops)? onPush;

  @override
  Future<SyncBatchResponse> pushBatch({
    required String accessToken,
    required List<Map<String, dynamic>> ops,
  }) async {
    pushedBatches.add(ops);
    if (onPush != null) return onPush!(ops);
    return SyncBatchResponse(
      outcomes: ops
          .map(
            (Map<String, dynamic> op) => SyncOpOutcome(
              mutationId: op['mutation_id'] as String,
              kind: SyncOpOutcomeKind.applied,
            ),
          )
          .toList(growable: false),
    );
  }

  @override
  Future<List<Map<String, dynamic>>> pullDelta({
    required String accessToken,
    required String tenantId,
    required SyncTableSpec spec,
    required DateTime? sinceUpdatedAtUtc,
    required String? sinceRowId,
    int limit = SyncTableCatalog.deltaPageLimit,
  }) async => const <Map<String, dynamic>>[];
}

class _FakeRealtime implements TenantRealtimeTransport {
  @override
  String? subscribedTopic;
  @override
  bool isConnected = false;
  final List<TenantRealtimeSignal> sentSignals = <TenantRealtimeSignal>[];

  @override
  Stream<TenantRealtimeSignal> get signals =>
      const Stream<TenantRealtimeSignal>.empty();

  @override
  Future<void> connect({
    required String tenantId,
    required String accessToken,
  }) async {
    subscribedTopic = 'tenant:$tenantId';
    isConnected = true;
  }

  @override
  Future<void> updateAccessToken(String accessToken) async {}

  @override
  Future<void> broadcastSignal(TenantRealtimeSignal signal) async {
    sentSignals.add(signal);
  }

  @override
  Future<void> disconnect() async {
    isConnected = false;
    subscribedTopic = null;
  }
}

Future<AppDatabase> _openMemoryDb(String tenantId) async {
  final AppDatabase db = AppDatabase(NativeDatabase.memory());
  await db.into(db.tenants).insert(
    TenantsCompanion.insert(
      id: tenantId,
      masterDeviceSerial: 'CP-WIN-AAAA-BBBB-0001',
    ),
  );
  return db;
}

void main() {
  test('Outbox coalesces mutable drafts but keeps ledger/stock append-only', () async {
    const String tenantId = '11111111-1111-4111-8111-111111111111';
    final AppDatabase db = await _openMemoryDb(tenantId);
    addTearDown(db.close);
    final SyncOutboxStore outbox = SyncOutboxStore(db, random: Random(42));

    // Edit same mutable gaming device draft 5 times offline -> 1 coalesced row!
    for (int i = 1; i <= 5; i++) {
      await outbox.enqueue(
        tenantId: tenantId,
        entityType: 'gaming_devices',
        entityId: 'dev-1',
        operation: SyncOperation.upsert,
        payload: <String, dynamic>{'id': 'dev-1', 'name': 'PS5 Room $i'},
      );
    }

    // Append-only ledger & stock movements MUST NEVER coalesce!
    await outbox.enqueue(
      tenantId: tenantId,
      entityType: 'journal_entry_bundle',
      entityId: 'je-1',
      operation: SyncOperation.rpc,
      payload: <String, dynamic>{'entry': <String, dynamic>{'id': 'je-1'}},
    );
    await outbox.enqueue(
      tenantId: tenantId,
      entityType: 'journal_entry_bundle',
      entityId: 'je-1',
      operation: SyncOperation.rpc,
      payload: <String, dynamic>{'entry': <String, dynamic>{'id': 'je-1'}},
    );
    await outbox.enqueue(
      tenantId: tenantId,
      entityType: 'stock_movements',
      entityId: 'sm-1',
      operation: SyncOperation.upsert,
      payload: <String, dynamic>{'id': 'sm-1', 'qty_delta': '-10.0000'},
    );
    await outbox.enqueue(
      tenantId: tenantId,
      entityType: 'stock_movements',
      entityId: 'sm-1',
      operation: SyncOperation.upsert,
      payload: <String, dynamic>{'id': 'sm-1', 'qty_delta': '-20.0000'},
    );

    final List<SyncOutboxRow> rows = await outbox.claimNextBatch(tenantId);
    expect(rows.length, 5);

    final SyncOutboxRow coalesced = rows.firstWhere(
      (SyncOutboxRow r) => r.entityType == 'gaming_devices',
    );
    final Map<String, dynamic> merged =
        jsonDecode(coalesced.payloadJson) as Map<String, dynamic>;
    expect(merged['name'], 'PS5 Room 5');
  });

  test('SyncQueueEngine enforces causal order, max batch 50, idempotency, backoff & DLQ', () async {
    const String tenantId = '11111111-1111-4111-8111-111111111111';
    final AppDatabase db = await _openMemoryDb(tenantId);
    addTearDown(db.close);
    final DateTime fakeNow = DateTime.utc(2026, 12, 28, 10);
    final SyncOutboxStore outbox = SyncOutboxStore(
      db,
      random: Random(7),
      clock: () => fakeNow,
    );
    final _FakeSyncRemote remote = _FakeSyncRemote();
    final _FakeRealtime realtime = _FakeRealtime();
    final SyncQueueEngine engine = SyncQueueEngine(
      db: db,
      outbox: outbox,
      remote: remote,
      realtime: realtime,
      tokenProvider: () async => 'jwt-token',
      tenantIdProvider: () => tenantId,
      isOnlineProvider: () => true,
      clock: () => fakeNow,
    );

    // Enqueue 65 ops in reverse causal order -> push must cap at 50 + 15.
    await outbox.enqueue(
      tenantId: tenantId,
      entityType: 'audit_logs',
      entityId: 'aud-1',
      operation: SyncOperation.upsert,
      payload: <String, dynamic>{'id': 'aud-1'},
    );
    for (int i = 0; i < 63; i++) {
      await outbox.enqueue(
        tenantId: tenantId,
        entityType: 'customers',
        entityId: 'cust-$i',
        operation: SyncOperation.upsert,
        payload: <String, dynamic>{'id': 'cust-$i', 'name': 'عميل $i'},
      );
    }
    await outbox.enqueue(
      tenantId: tenantId,
      entityType: 'branches',
      entityId: 'br-1',
      operation: SyncOperation.upsert,
      payload: <String, dynamic>{'id': 'br-1', 'name': 'الفرع الرئيسي'},
    );

    // Mark first op as duplicate, second as permanent error (DLQ), rest applied.
    bool firstCall = true;
    remote.onPush = (List<Map<String, dynamic>> ops) async {
      final List<SyncOpOutcome> out = <SyncOpOutcome>[];
      for (int i = 0; i < ops.length; i++) {
        final String id = ops[i]['mutation_id'] as String;
        if (firstCall && i == 0) {
          out.add(SyncOpOutcome(mutationId: id, kind: SyncOpOutcomeKind.duplicate));
        } else if (firstCall && i == 1) {
          out.add(
            SyncOpOutcome(
              mutationId: id,
              kind: SyncOpOutcomeKind.error,
              retryable: false,
              code: '42501',
              message: 'RBAC denied',
            ),
          );
        } else {
          out.add(SyncOpOutcome(mutationId: id, kind: SyncOpOutcomeKind.applied));
        }
      }
      firstCall = false;
      return SyncBatchResponse(outcomes: out);
    };

    final SyncCycleResult result = await engine.syncNow();
    expect(remote.pushedBatches.length, 2);
    expect(remote.pushedBatches[0].length, 50);
    expect(remote.pushedBatches[1].length, 15);
    // Strict causal order: `branches` FIRST, `audit_logs` LAST!
    expect(remote.pushedBatches[0].first['entity_type'], 'branches');
    expect(remote.pushedBatches[1].last['entity_type'], 'audit_logs');
    expect(result.pushedDuplicate, 1);
    expect(result.pushedDeadLetter, 1);
    expect(result.pushedApplied, 63);

    // DLQ item preserved safely for review & retryable.
    final SyncStatusSnapshot snap = await outbox.loadSnapshot(tenantId);
    expect(snap.needsReviewCount, 1);
    expect(snap.deadLetterItems.first.lastError, 'RBAC denied');

    final String dlqJson = await outbox.exportDeadLettersJson(tenantId);
    expect(dlqJson, contains('RBAC denied'));

    await outbox.retryDeadLetter(snap.deadLetterItems.first.mutationId);
    final SyncStatusSnapshot afterRetry = await outbox.loadSnapshot(tenantId);
    expect(afterRetry.needsReviewCount, 0);
    expect(afterRetry.pendingCount, 1);

    // Backoff schedule bounds (±20% jitter).
    final Duration firstDelay = outbox.computeBackoff(1);
    expect(firstDelay.inMilliseconds, inInclusiveRange(1600, 2400));
    final Duration sixthDelay = outbox.computeBackoff(6);
    expect(sixthDelay.inMilliseconds, inInclusiveRange(480000, 720000));
  });

  test('Single-flight mutex blocks overlapping syncNow cycles', () async {
    const String tenantId = '11111111-1111-4111-8111-111111111111';
    final AppDatabase db = await _openMemoryDb(tenantId);
    addTearDown(db.close);
    final SyncOutboxStore outbox = SyncOutboxStore(db);
    final _FakeSyncRemote remote = _FakeSyncRemote();
    final _FakeRealtime realtime = _FakeRealtime();

    await outbox.enqueue(
      tenantId: tenantId,
      entityType: 'customers',
      entityId: 'cust-1',
      operation: SyncOperation.upsert,
      payload: <String, dynamic>{'id': 'cust-1'},
    );

    remote.onPush = (List<Map<String, dynamic>> ops) async {
      await Future<void>.delayed(const Duration(milliseconds: 80));
      return SyncBatchResponse(
        outcomes: ops
            .map(
              (Map<String, dynamic> op) => SyncOpOutcome(
                mutationId: op['mutation_id'] as String,
                kind: SyncOpOutcomeKind.applied,
              ),
            )
            .toList(growable: false),
      );
    };

    final SyncQueueEngine engine = SyncQueueEngine(
      db: db,
      outbox: outbox,
      remote: remote,
      realtime: realtime,
      tokenProvider: () async => 'jwt',
      tenantIdProvider: () => tenantId,
      isOnlineProvider: () => true,
    );
    addTearDown(engine.dispose);

    final Future<SyncCycleResult> first = engine.syncNow();
    final SyncCycleResult second = await engine.syncNow();
    final SyncCycleResult firstDone = await first;

    expect(second.skippedBecauseBusy, isTrue);
    expect(firstDone.pushedApplied, 1);
  });
}
