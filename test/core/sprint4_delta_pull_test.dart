import 'package:classico_pro/core/accounting/scaled_qty.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/sync/sync_delta_applier.dart';
import 'package:classico_pro/core/sync/sync_models.dart';
import 'package:classico_pro/core/sync/sync_outbox_store.dart';
import 'package:classico_pro/core/sync/sync_payload_codec.dart';
import 'package:classico_pro/core/sync/sync_queue_engine.dart';
import 'package:classico_pro/core/sync/sync_remote_transport.dart';
import 'package:classico_pro/core/sync/sync_table_catalog.dart';
import 'package:classico_pro/core/sync/tenant_realtime_client.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

class _PullFakeRemote implements SyncRemoteTransport {
  final List<String> pulledSelects = <String>[];
  final Map<String, List<Map<String, dynamic>>> serverTables =
      <String, List<Map<String, dynamic>>>{};

  @override
  Future<SyncBatchResponse> pushBatch({
    required String accessToken,
    required List<Map<String, dynamic>> ops,
  }) async => const SyncBatchResponse(outcomes: <SyncOpOutcome>[]);

  @override
  Future<List<Map<String, dynamic>>> pullDelta({
    required String accessToken,
    required String tenantId,
    required SyncTableSpec spec,
    required DateTime? sinceUpdatedAtUtc,
    required String? sinceRowId,
    int limit = SyncTableCatalog.deltaPageLimit,
  }) async {
    pulledSelects.add('${spec.tableName}:${spec.selectParam}');
    final List<Map<String, dynamic>> all =
        serverTables[spec.tableName] ?? const <Map<String, dynamic>>[];
    return all
        .where((Map<String, dynamic> row) {
          if (sinceUpdatedAtUtc == null) return true;
          final DateTime? ts = SyncPayloadCodec.parseUtcTimestamp(
            row[spec.cursorTimestampColumn],
          );
          if (ts == null) return false;
          if (ts.isAfter(sinceUpdatedAtUtc)) return true;
          if (ts.isAtSameMomentAs(sinceUpdatedAtUtc) && sinceRowId != null) {
            return (row[spec.primaryKeyColumn]?.toString() ?? '').compareTo(
                  sinceRowId,
                ) >
                0;
          }
          return false;
        })
        .take(limit)
        .toList(growable: false);
  }
}

class _NoopRealtime implements TenantRealtimeTransport {
  @override
  String? get subscribedTopic => null;
  @override
  bool get isConnected => false;
  @override
  Stream<TenantRealtimeSignal> get signals =>
      const Stream<TenantRealtimeSignal>.empty();
  @override
  Future<void> connect({
    required String tenantId,
    required String accessToken,
  }) async {}
  @override
  Future<void> updateAccessToken(String accessToken) async {}
  @override
  Future<void> broadcastSignal(TenantRealtimeSignal signal) async {}
  @override
  Future<void> disconnect() async {}
}

void main() {
  test('SyncPayloadCodec converts ScaledQty, booleans, timestamps & strips password_hash', () {
    final SyncTableSpec ingSpec = SyncTableCatalog.byName['raw_ingredients']!;
    final Map<String, dynamic> cloud = SyncPayloadCodec.toCloudPayload(
      ingSpec,
      <String, Object?>{
        'id': 'ing-1',
        'tenant_id': 't-1',
        'name': 'بن محوج',
        'base_unit': 'g',
        'current_qty': ScaledQty.parse('5000.25').scaled,
        'min_threshold': ScaledQty.parse('250').scaled,
        'wac_cost_piasters_per_unit': ScaledQty.parse('36.5').scaled,
        'is_active': 1,
        'created_at': '2026-12-28T08:00:00.000Z',
        'updated_at': '2026-12-28T08:00:00.000Z',
        'deleted_at': null,
      },
    );
    expect(cloud['current_qty'], '5000.2500');
    expect(cloud['min_threshold'], '250.0000');
    expect(cloud['wac_cost_piasters_per_unit'], '36.5000');
    expect(cloud['is_active'], isTrue);

    final Map<String, Object?> roundTripped = SyncPayloadCodec.toLocalRow(
      ingSpec,
      cloud,
    );
    expect(roundTripped['current_qty'], 50002500);
    expect(roundTripped['is_active'], 1);

    final SyncTableSpec userSpec = SyncTableCatalog.byName['users']!;
    expect(userSpec.pullColumns, isNot(contains('password_hash')));
    expect(userSpec.pullColumns, isNot(contains('pin_hash')));
  });

  test('Delta pull uses explicit columns, tie-break cursor, soft delete & version merge', () async {
    const String tenantId = '11111111-1111-4111-8111-111111111111';
    final AppDatabase db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.into(db.tenants).insert(
      TenantsCompanion.insert(
        id: tenantId,
        masterDeviceSerial: 'CP-WIN-AAAA-BBBB-0001',
      ),
    );
    final SyncOutboxStore outbox = SyncOutboxStore(db);
    final SyncDeltaApplier applier = SyncDeltaApplier(db, outbox);

    await db.into(db.gamingDevices).insert(
      GamingDevicesCompanion.insert(
        id: 'dev-1',
        tenantId: tenantId,
        name: 'PS5 1',
      ),
    );
    await db.into(db.users).insert(
      UsersCompanion.insert(
        id: 'user-1',
        tenantId: tenantId,
        username: 'admin',
        passwordHash: 'hash',
      ),
    );
    await db.into(db.sessions).insert(
      SessionsCompanion.insert(
        id: 'sess-1',
        tenantId: tenantId,
        gamingDeviceId: 'dev-1',
        gamingDeviceName: 'PS5 1',
        status: const Value<String>('closed'),
        startTimeUtc: DateTime.utc(2026, 12, 28, 7),
        hourlyRatePiasters: 5000,
        paymentStatus: const Value<String>('cash'),
        processedByUserId: const Value<String?>('user-1'),
        version: const Value<int>(3),
      ),
    );

    // Stale server snapshot tries to reopen closed session at v1 -> BLOCKED!
    final ({int applied, int rejectedCrossTenant}) mergeRes =
        await applier.applyPage(
          expectedTenantId: tenantId,
          spec: SyncTableCatalog.byName['sessions']!,
          rows: <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'sess-1',
              'tenant_id': tenantId,
              'gaming_device_id': 'dev-1',
              'gaming_device_name': 'PS5 1',
              'status': 'running',
              'payment_status': 'open',
              'start_time_utc': '2026-12-28T07:00:00.000Z',
              'hourly_rate_piasters': 5000,
              'version': 1,
              'updated_at': '2026-12-28T07:30:00.000Z',
            },
          ],
        );
    expect(mergeRes.applied, 0);
    final SessionRow preserved = await (db.select(
      db.sessions,
    )..where(($SessionsTable t) => t.id.equals('sess-1'))).getSingle();
    expect(preserved.status, 'closed');
    expect(preserved.version, 3);

    // Explicit column list check (no `select('*')`) + tie-break cursor.
    final _PullFakeRemote remote = _PullFakeRemote();
    remote.serverTables['customers'] = <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'cust-a',
        'tenant_id': tenantId,
        'name': 'أحمد',
        'updated_at': '2026-12-28T08:00:00.000Z',
        'deleted_at': null,
      },
      <String, dynamic>{
        'id': 'cust-b',
        'tenant_id': tenantId,
        'name': 'عميل محذوف',
        'updated_at': '2026-12-28T08:00:00.000Z',
        'deleted_at': '2026-12-28T08:00:00.000Z',
      },
    ];
    // Remote user row omits password_hash -> safe sentinel inserted!
    remote.serverTables['users'] = <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'user-remote',
        'tenant_id': tenantId,
        'username': 'cashier_remote',
        'role': 'cashier',
        'updated_at': '2026-12-28T08:05:00.000Z',
      },
    ];

    final SyncQueueEngine engine = SyncQueueEngine(
      db: db,
      outbox: outbox,
      remote: remote,
      realtime: _NoopRealtime(),
      tokenProvider: () async => 'jwt',
      tenantIdProvider: () => tenantId,
      isOnlineProvider: () => true,
    );
    await engine.syncNow(tablesOverride: const <String>['customers', 'users']);
    expect(remote.pulledSelects.first, isNot(contains('*')));
    expect(remote.pulledSelects.first, contains('customers:id,tenant_id,name'));

    final SyncCursorRow? cursor = await outbox.readCursor(tenantId, 'customers');
    expect(cursor?.lastRowId, 'cust-b');

    final UserRow remoteUser = await (db.select(
      db.users,
    )..where(($UsersTable t) => t.id.equals('user-remote'))).getSingle();
    expect(remoteUser.passwordHash, SyncDeltaApplier.remoteUserSentinelHash);
  });
}
