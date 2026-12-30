import 'dart:async';
import 'dart:io';

import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/sync/sync_delta_applier.dart';
import 'package:classico_pro/core/sync/sync_models.dart';
import 'package:classico_pro/core/sync/sync_outbox_store.dart';
import 'package:classico_pro/core/sync/sync_queue_engine.dart';
import 'package:classico_pro/core/sync/sync_remote_transport.dart';
import 'package:classico_pro/core/sync/sync_table_catalog.dart';
import 'package:classico_pro/core/sync/tenant_realtime_client.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

class _RevokingRemote implements SyncRemoteTransport {
  @override
  Future<SyncBatchResponse> pushBatch({
    required String accessToken,
    required List<Map<String, dynamic>> ops,
  }) async {
    throw const SyncException(
      statusCode: 403,
      message: 'DEVICE_REVOKED_BY_MASTER',
      isAuthRevoked: true,
      isRetryable: false,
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

class _ControlledRealtime implements TenantRealtimeTransport {
  final StreamController<TenantRealtimeSignal> controller =
      StreamController<TenantRealtimeSignal>.broadcast();
  @override
  String? subscribedTopic;
  @override
  bool isConnected = false;

  @override
  Stream<TenantRealtimeSignal> get signals => controller.stream;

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
  Future<void> broadcastSignal(TenantRealtimeSignal signal) async {}

  @override
  Future<void> disconnect() async {
    isConnected = false;
    subscribedTopic = null;
  }

  Future<void> close() => controller.close();
}

void main() {
  test('Cross-Tree SQL Guard: 0006_sync_batch_rpc enforces SECURITY INVOKER & RLS', () {
    final File sqlFile = File(
      'supabase/migrations/20261227000006_sync_batch_rpc.sql',
    );
    expect(sqlFile.existsSync(), isTrue);
    final String code = sqlFile
        .readAsStringSync()
        .split('\n')
        .where((String l) => !l.trimLeft().startsWith('--'))
        .join('\n');
    final String lower = code.toLowerCase();

    expect(lower, contains('security invoker'));
    expect(lower, isNot(contains('security definer')));
    expect(lower, contains('set search_path = public, app_security'));
    expect(lower, contains('auth_can_write_operational()'));
    expect(lower, contains('cross_tenant_write_blocked'));
    expect(lower, contains('batch_limit_exceeded'));
    expect(lower, contains('processed_mutations'));
    expect(lower, contains('journal_entry_bundle'));
    expect(lower, contains('unbalanced_journal_bundle'));
    expect(lower, contains('revoke execute on function public.rpc_push_sync_batch(jsonb) from public, anon'));
    expect(RegExp(r'using\s*\(\s*true\s*\)', caseSensitive: false).hasMatch(code), isFalse);
    expect(lower, isNot(contains('x-machine-id')));
  });

  test('Tenant A delta applier strictly rejects Tenant B rows & Realtime drops cross-tree signals', () async {
    const String tenantA = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
    const String tenantB = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

    final AppDatabase db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.into(db.tenants).insert(
      TenantsCompanion.insert(
        id: tenantA,
        masterDeviceSerial: 'CP-WIN-AAAA-0000-0001',
      ),
    );
    final SyncOutboxStore outbox = SyncOutboxStore(db);
    final SyncDeltaApplier applier = SyncDeltaApplier(db, outbox);

    final ({int applied, int rejectedCrossTenant}) res = await applier.applyPage(
      expectedTenantId: tenantA,
      spec: SyncTableCatalog.byName['customers']!,
      rows: <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'cust-a1',
          'tenant_id': tenantA,
          'name': 'عميل مشترك A',
          'updated_at': '2026-12-28T09:00:00.000Z',
        },
        <String, dynamic>{
          'id': 'cust-b-leak',
          'tenant_id': tenantB,
          'name': 'بيانات سرية مشترك B',
          'updated_at': '2026-12-28T09:01:00.000Z',
        },
      ],
    );

    expect(res.applied, 1);
    expect(res.rejectedCrossTenant, 1);

    final List<CustomerRow> rows = await db.select(db.customers).get();
    expect(rows.length, 1);
    expect(rows.single.tenantId, tenantA);

    // Broadcast signal payload must contain ZERO PII/money/phone fields!
    final Map<String, dynamic> wire = const TenantRealtimeSignal(
      type: TenantSignalType.dataChanged,
      tenantId: tenantA,
      table: 'customers',
    ).toSignalPayload();
    for (final String k in wire.keys) {
      expect(
        TenantRealtimeSignal.allowedPayloadKeys,
        contains(k),
        reason: 'Unexpected non-signal field on Realtime broadcast: $k',
      );
    }

    // Verify private channel topic scoping & cross-tree drop + revocation scoping.
    final _ControlledRealtime rt = _ControlledRealtime();
    addTearDown(rt.close);
    String? revokedReason;
    final SyncQueueEngine engine = SyncQueueEngine(
      db: db,
      outbox: outbox,
      remote: _RevokingRemote(),
      realtime: rt,
      tokenProvider: () async => 'jwt-a',
      tenantIdProvider: () => tenantA,
      isOnlineProvider: () => true,
      onDeviceRevoked: (String reason) async => revokedReason = reason,
    );
    await engine.startRealtime(currentDeviceSerial: 'CP-AND-SUB1-0000-0002');
    expect(rt.subscribedTopic, 'tenant:$tenantA');

    // Cross-tree revocation injected for Tenant B -> MUST BE IGNORED!
    rt.controller.add(
      const TenantRealtimeSignal(
        type: TenantSignalType.deviceRevoked,
        tenantId: tenantB,
        targetDeviceSerial: 'CP-AND-SUB1-0000-0002',
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(revokedReason, isNull);
    expect(rt.isConnected, isTrue);

    // Same-tree revocation targeting ANOTHER device -> MUST BE IGNORED!
    rt.controller.add(
      const TenantRealtimeSignal(
        type: TenantSignalType.deviceRevoked,
        tenantId: tenantA,
        targetDeviceSerial: 'CP-AND-OTHER-0000-0009',
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(revokedReason, isNull);

    // Server 403 on push MUST disconnect Realtime & trigger revocation wipe!
    await outbox.enqueue(
      tenantId: tenantA,
      entityType: 'customers',
      entityId: 'cust-a2',
      operation: SyncOperation.upsert,
      payload: <String, dynamic>{'id': 'cust-a2'},
    );
    final SyncCycleResult pushRes = await engine.syncNow();
    expect(pushRes.revokedByServer, isTrue);
    expect(revokedReason, contains('DEVICE_REVOKED_BY_MASTER'));
    expect(rt.isConnected, isFalse);

    // Verify local wipe leaves ZERO rows across ALL 35 tables & keeps triggers!
    await db.into(db.auditLogs).insert(
      AuditLogsCompanion.insert(
        id: 'aud-wipe-1',
        tenantId: tenantA,
        action: 'test_action',
        entityType: 'customer',
      ),
    );
    await db.wipeAllTenantData();

    for (final TableInfo<Table, Object?> table in db.allTables) {
      final QueryRow row = await db
          .customSelect('SELECT COUNT(*) AS cnt FROM "${table.actualTableName}";')
          .getSingle();
      expect(row.read<int>('cnt'), 0, reason: '${table.actualTableName} not wiped!');
    }

    // Re-insert tenant + audit log, then verify immutability trigger still blocks UPDATE!
    await db.into(db.tenants).insert(
      TenantsCompanion.insert(
        id: tenantA,
        masterDeviceSerial: 'CP-WIN-AAAA-0000-0001',
      ),
    );
    await db.into(db.auditLogs).insert(
      AuditLogsCompanion.insert(
        id: 'aud-post-wipe',
        tenantId: tenantA,
        action: 'verify_trigger',
        entityType: 'system',
      ),
    );
    await expectLater(
      db.customStatement(
        "UPDATE audit_logs SET action = 'tampered' WHERE id = 'aud-post-wipe';",
      ),
      throwsA(isA<Exception>()),
    );
  });
}
