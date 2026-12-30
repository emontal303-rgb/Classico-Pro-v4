import 'package:classico_pro/core/accounting/ledger_account_codes.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/transfers/transfer_models.dart';
import 'package:drift/drift.dart' as drift;
import 'package:flutter_test/flutter_test.dart';

import 'sprint3_test_fixture.dart';

void main() {
  late Sprint3Fixture fx;

  setUp(() async {
    fx = await Sprint3Fixture.create();
  });

  tearDown(() async {
    await fx.dispose();
  });

  test('room -> room transfers running session with zero seconds lost & audit log', () async {
    await fx.db.operationsDao.insertSession(
      SessionsCompanion.insert(
        id: 'sess-1',
        tenantId: Sprint3Fixture.tenantId,
        gamingDeviceId: 'dev-1',
        gamingDeviceName: 'PS5-1',
        startTimeUtc: Sprint3Fixture.t0,
        hourlyRatePiasters: 8000,
        prepaidSeconds: const drift.Value<int>(3600),
      ),
    );
    await fx.db.operationsDao.insertSessionOrder(
      SessionOrdersCompanion.insert(
        id: 'ord-1',
        tenantId: Sprint3Fixture.tenantId,
        sessionId: 'sess-1',
        menuItemId: const drift.Value<String?>(Sprint3Fixture.coffeeItemId),
        itemNameSnapshot: 'قهوة تركي',
        unitPricePiasters: 2500,
        qty: 2,
        totalPiasters: 5000,
      ),
    );

    final TransferResult xfer = await fx.transfers.transferSessionToSession(
      tenantId: Sprint3Fixture.tenantId,
      sourceSessionId: 'sess-1',
      targetDeviceId: 'dev-2',
      processedByUserId: Sprint3Fixture.cashierId,
      nowUtc: Sprint3Fixture.t0.add(const Duration(minutes: 20)),
    );

    final SessionRow src =
        (await fx.db.operationsDao.getSession(Sprint3Fixture.tenantId, 'sess-1'))!;
    final SessionRow dst =
        (await fx.db.operationsDao.getSession(Sprint3Fixture.tenantId, xfer.destinationId))!;
    expect(src.status, 'transferred');
    expect(src.destinationRef, 'session:${dst.id}');
    expect(dst.status, 'running');
    expect(dst.gamingDeviceId, 'dev-2');
    expect(dst.startTimeUtc.toUtc(), Sprint3Fixture.t0);
    expect(dst.hourlyRatePiasters, 8000);
    expect(dst.prepaidSeconds, 3600);
    expect(dst.originSessionId, 'sess-1');
    expect(dst.ordersTotalPiasters, 5000);
    expect(xfer.auditLogId, isNotNull);
  });

  test('lounge -> room preserves distinct price snapshots (no clobber merge)', () async {
    await fx.db.operationsDao.insertSession(
      SessionsCompanion.insert(
        id: 'sess-r',
        tenantId: Sprint3Fixture.tenantId,
        gamingDeviceId: 'dev-1',
        gamingDeviceName: 'PS5-1',
        startTimeUtc: Sprint3Fixture.t0,
        hourlyRatePiasters: 6000,
      ),
    );
    await fx.db.operationsDao.insertSessionOrder(
      SessionOrdersCompanion.insert(
        id: 's-ord-old',
        tenantId: Sprint3Fixture.tenantId,
        sessionId: 'sess-r',
        menuItemId: const drift.Value<String?>(Sprint3Fixture.coffeeItemId),
        itemNameSnapshot: 'قهوة تركي',
        unitPricePiasters: 2000,
        qty: 1,
        totalPiasters: 2000,
      ),
    );
    await fx.db.operationsDao.insertLoungeInvoice(
      LoungeInvoicesCompanion.insert(
        id: 'lng-1',
        tenantId: Sprint3Fixture.tenantId,
        tableLabel: 'ترابيزة 1',
      ),
    );
    await fx.db.operationsDao.insertLoungeInvoiceItem(
      LoungeInvoiceItemsCompanion.insert(
        id: 'l-item-new',
        tenantId: Sprint3Fixture.tenantId,
        loungeInvoiceId: 'lng-1',
        menuItemId: const drift.Value<String?>(Sprint3Fixture.coffeeItemId),
        itemNameSnapshot: 'قهوة تركي',
        unitPricePiasters: 2500,
        qty: 2,
        totalPiasters: 5000,
      ),
    );

    await fx.transfers.transferLoungeToSession(
      tenantId: Sprint3Fixture.tenantId,
      sourceLoungeInvoiceId: 'lng-1',
      targetSessionId: 'sess-r',
      processedByUserId: Sprint3Fixture.cashierId,
      nowUtc: Sprint3Fixture.t0.add(const Duration(minutes: 10)),
    );

    final List<SessionOrderRow> orders = await fx.db.operationsDao
        .listSessionOrders(Sprint3Fixture.tenantId, 'sess-r');
    expect(orders.length, 2);
    expect(
      orders.map((SessionOrderRow o) => o.unitPricePiasters),
      containsAll(<int>[2000, 2500]),
    );
    expect(
      (await fx.db.operationsDao.getLoungeInvoice(Sprint3Fixture.tenantId, 'lng-1'))!
          .status,
      'transferred',
    );
    expect(
      (await fx.db.operationsDao.getSession(Sprint3Fixture.tenantId, 'sess-r'))!
          .ordersTotalPiasters,
      7000,
    );
  });

  test('room -> lounge full close preserves 4010 vs 4020 revenue split on settle', () async {
    await fx.db.operationsDao.insertSession(
      SessionsCompanion.insert(
        id: 'sess-full',
        tenantId: Sprint3Fixture.tenantId,
        gamingDeviceId: 'dev-1',
        gamingDeviceName: 'PS5-1',
        startTimeUtc: Sprint3Fixture.t0,
        hourlyRatePiasters: 6000,
      ),
    );
    await fx.db.operationsDao.insertSessionOrder(
      SessionOrdersCompanion.insert(
        id: 's-full-ord',
        tenantId: Sprint3Fixture.tenantId,
        sessionId: 'sess-full',
        menuItemId: const drift.Value<String?>(Sprint3Fixture.coffeeItemId),
        itemNameSnapshot: 'قهوة تركي',
        unitPricePiasters: 2500,
        qty: 2,
        totalPiasters: 5000,
      ),
    );

    final TransferResult toLounge = await fx.transfers.transferSessionToLounge(
      tenantId: Sprint3Fixture.tenantId,
      sourceSessionId: 'sess-full',
      mode: RoomToLoungeMode.fullSessionClose,
      processedByUserId: Sprint3Fixture.cashierId,
      nowUtc: Sprint3Fixture.t0.add(const Duration(hours: 1)),
    );
    final SettlementResult settled = await fx.settlement.settleLoungeInvoice(
      tenantId: Sprint3Fixture.tenantId,
      loungeInvoiceId: toLounge.destinationId,
      split: const PaymentSplit(cashPiasters: 6000, instapayPiasters: 5000),
      processedByUserId: Sprint3Fixture.cashierId,
      nowUtc: Sprint3Fixture.t0.add(const Duration(hours: 1, minutes: 2)),
    );

    expect(settled.timeRevenuePiasters, 6000);
    expect(settled.cafeRevenuePiasters, 5000);
    expect(settled.cogsPiasters, 1000);
    expect(settled.paymentStatus, 'split');
    expect(
      await fx.db.accountingDao.sumAccountPiasters(
        tenantId: Sprint3Fixture.tenantId,
        accountCode: LedgerAccountCodes.psRevenue,
      ),
      -6000,
    );
    expect(
      await fx.db.accountingDao.sumAccountPiasters(
        tenantId: Sprint3Fixture.tenantId,
        accountCode: LedgerAccountCodes.cafeRevenue,
      ),
      -5000,
    );
  });
}
