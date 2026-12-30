import 'package:classico_pro/core/accounting/accounting_exception.dart';
import 'package:classico_pro/core/accounting/ledger_account_codes.dart';
import 'package:classico_pro/core/accounting/scaled_qty.dart';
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

  test('credit transfers, direct order debt, partial payments, and no double-counting', () async {
    await fx.db.operationsDao.insertSession(
      SessionsCompanion.insert(
        id: 'sess-cr',
        tenantId: Sprint3Fixture.tenantId,
        gamingDeviceId: 'dev-1',
        gamingDeviceName: 'PS5-1',
        startTimeUtc: Sprint3Fixture.t0,
        hourlyRatePiasters: 6000,
      ),
    );
    await fx.db.operationsDao.insertSessionOrder(
      SessionOrdersCompanion.insert(
        id: 'ord-cr',
        tenantId: Sprint3Fixture.tenantId,
        sessionId: 'sess-cr',
        menuItemId: const drift.Value<String?>(Sprint3Fixture.coffeeItemId),
        itemNameSnapshot: 'قهوة تركي',
        unitPricePiasters: 2500,
        qty: 1,
        totalPiasters: 2500,
      ),
    );

    await fx.transfers.transferSessionToCustomer(
      tenantId: Sprint3Fixture.tenantId,
      sessionId: 'sess-cr',
      customerId: Sprint3Fixture.customerId,
      processedByUserId: Sprint3Fixture.cashierId,
      nowUtc: Sprint3Fixture.t0.add(const Duration(hours: 1)),
    );
    expect(
      (await fx.db.operationsDao.getCustomer(Sprint3Fixture.tenantId, Sprint3Fixture.customerId))!
          .balancePiasters,
      8500,
    );
    expect(
      (await fx.db.inventoryDao.getIngredient(Sprint3Fixture.tenantId, Sprint3Fixture.coffeeIngId))!
          .currentQty,
      990 * ScaledQty.scale,
    );

    final CustomerDebtResult direct = await fx.customerAccounts
        .addOrderDebtToCustomer(
          tenantId: Sprint3Fixture.tenantId,
          customerId: Sprint3Fixture.customerId,
          menuItemId: Sprint3Fixture.coffeeItemId,
          qty: 2,
          processedByUserId: Sprint3Fixture.cashierId,
          nowUtc: Sprint3Fixture.t0.add(const Duration(hours: 1, minutes: 5)),
        );
    expect(direct.newBalancePiasters, 13500);
    expect(direct.cogsPiasters, 1000);
    expect(
      (await fx.db.operationsDao.getLoungeInvoice(Sprint3Fixture.tenantId, direct.loungeInvoiceId))!
          .paymentStatus,
      'credit',
    );

    expect(
      () => fx.customerAccounts.addOrderDebtToCustomer(
        tenantId: Sprint3Fixture.tenantId,
        customerId: Sprint3Fixture.customerId,
        menuItemId: Sprint3Fixture.coffeeItemId,
        qty: 3,
        processedByUserId: Sprint3Fixture.cashierId,
      ),
      throwsA(
        isA<AccountingException>().having(
          (AccountingException e) => e.code,
          'code',
          'CREDIT_LIMIT_EXCEEDED',
        ),
      ),
    );

    expect(
      () => fx.customerAccounts.recordCustomerPayment(
        tenantId: Sprint3Fixture.tenantId,
        customerId: Sprint3Fixture.customerId,
        amountPiasters: 14000,
        method: 'cash',
        processedByUserId: Sprint3Fixture.cashierId,
      ),
      throwsA(
        isA<AccountingException>().having(
          (AccountingException e) => e.code,
          'code',
          'OVERPAYMENT_NOT_ALLOWED',
        ),
      ),
    );

    expect(
      () => fx.customerAccounts.archiveCustomerIfZero(
        tenantId: Sprint3Fixture.tenantId,
        customerId: Sprint3Fixture.customerId,
        processedByUserId: Sprint3Fixture.cashierId,
      ),
      throwsA(
        isA<AccountingException>().having(
          (AccountingException e) => e.code,
          'code',
          'CUSTOMER_NON_ZERO_BALANCE',
        ),
      ),
    );

    final p1 = await fx.customerAccounts.recordCustomerPayment(
      tenantId: Sprint3Fixture.tenantId,
      customerId: Sprint3Fixture.customerId,
      amountPiasters: 5000,
      method: 'cash',
      processedByUserId: Sprint3Fixture.cashierId,
      nowUtc: Sprint3Fixture.t0.add(const Duration(hours: 2)),
    );
    expect(p1.newBalancePiasters, 8500);
    await fx.customerAccounts.recordCustomerPayment(
      tenantId: Sprint3Fixture.tenantId,
      customerId: Sprint3Fixture.customerId,
      amountPiasters: 8500,
      method: 'instapay',
      processedByUserId: Sprint3Fixture.cashierId,
      nowUtc: Sprint3Fixture.t0.add(const Duration(hours: 3)),
    );
    expect(
      await fx.db.accountingDao.sumCreditCollectionsPiasters(
        tenantId: Sprint3Fixture.tenantId,
        arAccountCode: LedgerAccountCodes.customerReceivables,
      ),
      13500,
    );
    final DailyFinancialSummaryRow? summary = await fx.db.accountingDao
        .getDailySummary(
          tenantId: Sprint3Fixture.tenantId,
          branchId: null,
          summaryDate: '2026-12-27',
        );
    expect(summary!.creditCollectedPiasters, 13500);
    expect(summary.psRevenuePiasters, 6000);
    expect(summary.loungeRevenuePiasters, 7500);

    final List<CustomerLedgerRow> ledger = await fx.db.accountingDao
        .getCustomerLedgerHistory(
          Sprint3Fixture.tenantId,
          Sprint3Fixture.customerId,
        );
    expect(ledger.length, 5);
    expect(
      ledger.every(
        (CustomerLedgerRow l) => l.processedByUserId == Sprint3Fixture.cashierId,
      ),
      isTrue,
    );

    await fx.customerAccounts.archiveCustomerIfZero(
      tenantId: Sprint3Fixture.tenantId,
      customerId: Sprint3Fixture.customerId,
      processedByUserId: Sprint3Fixture.cashierId,
    );
    expect(
      (await fx.db.operationsDao.getCustomer(Sprint3Fixture.tenantId, Sprint3Fixture.customerId))!
          .isArchived,
      isTrue,
    );

    // Atomic payment void reverses GL + customer_ledger + re-opens archived customer!
    await fx.voucherReversal.voidCustomerPayment(
      tenantId: Sprint3Fixture.tenantId,
      paymentJournalId: p1.journalEntryId,
      paymentLedgerId: p1.customerLedgerId,
      processedByUserId: Sprint3Fixture.cashierId,
      reason: 'خطأ في إيصال السداد',
      nowUtc: Sprint3Fixture.t0.add(const Duration(hours: 4)),
    );
    expect(
      await fx.db.accountingDao.sumCreditCollectionsPiasters(
        tenantId: Sprint3Fixture.tenantId,
        arAccountCode: LedgerAccountCodes.customerReceivables,
      ),
      8500,
    );
    final CustomerRow reopened = (await fx.db.operationsDao.getCustomer(
      Sprint3Fixture.tenantId,
      Sprint3Fixture.customerId,
    ))!;
    expect(reopened.balancePiasters, 5000);
    expect(reopened.isArchived, isFalse);
  });
}
