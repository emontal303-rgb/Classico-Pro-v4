import 'dart:convert';

import 'package:classico_pro/core/accounting/accounting_exception.dart';
import 'package:classico_pro/core/accounting/ledger_account_codes.dart';
import 'package:classico_pro/core/accounting/posting_service.dart';
import 'package:classico_pro/core/accounting/scaled_qty.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/inventory/recipe_models.dart';
import 'package:classico_pro/core/transfers/transfer_models.dart';
import 'package:drift/drift.dart' as drift;
import 'package:flutter_test/flutter_test.dart';

import 'sprint3_test_fixture.dart';

void main() {
  late Sprint3Fixture fx;

  setUp(() async => fx = await Sprint3Fixture.create());
  tearDown(() async => fx.dispose());

  test('Duplicate running session blocked, DAOs isolated, and 5050 hits net profit', () async {
    await fx.db.operationsDao.insertSession(
      SessionsCompanion.insert(
        id: 's-dup-1',
        tenantId: Sprint3Fixture.tenantId,
        gamingDeviceId: 'dev-1',
        gamingDeviceName: 'PS5-1',
        startTimeUtc: Sprint3Fixture.t0,
        hourlyRatePiasters: 6000,
      ),
    );
    expect(
      () => fx.db.operationsDao.insertSession(
        SessionsCompanion.insert(
          id: 's-dup-2',
          tenantId: Sprint3Fixture.tenantId,
          gamingDeviceId: 'dev-1',
          gamingDeviceName: 'PS5-1',
          startTimeUtc: Sprint3Fixture.t0,
          hourlyRatePiasters: 6000,
        ),
      ),
      throwsA(isA<Exception>()),
    );

    expect(await fx.db.operationsDao.getSession('other', 's-dup-1'), isNull);
    expect(await fx.db.operationsDao.getCustomer('other', Sprint3Fixture.customerId), isNull);
    expect(await fx.db.inventoryDao.getIngredient('other', Sprint3Fixture.coffeeIngId), isNull);

    await fx.posting.postEntry(
      tenantId: Sprint3Fixture.tenantId,
      entryKind: 'shift_variance',
      processedByUserId: Sprint3Fixture.cashierId,
      postedAtUtc: Sprint3Fixture.t0,
      lines: const <JournalLineDraft>[
        JournalLineDraft(accountCode: LedgerAccountCodes.cashVariance, amountPiasters: 400),
        JournalLineDraft(accountCode: LedgerAccountCodes.cashDrawer, amountPiasters: -400),
      ],
    );
    final DailyFinancialSummaryRow? sum = await fx.db.accountingDao.getDailySummary(
      tenantId: Sprint3Fixture.tenantId,
      branchId: null,
      summaryDate: '2026-12-27',
    );
    expect(sum!.netProfitPiasters, -400);
  });

  test('Complimentary 0.00 session posts COGS, and room->lounge guards hold', () async {
    await fx.db.operationsDao.insertSession(
      SessionsCompanion.insert(
        id: 's-free',
        tenantId: Sprint3Fixture.tenantId,
        gamingDeviceId: 'dev-1',
        gamingDeviceName: 'PS5-1',
        startTimeUtc: Sprint3Fixture.t0,
        hourlyRatePiasters: 0,
      ),
    );
    await fx.db.operationsDao.insertSessionOrder(
      SessionOrdersCompanion.insert(
        id: 'ord-free',
        tenantId: Sprint3Fixture.tenantId,
        sessionId: 's-free',
        menuItemId: const drift.Value<String?>(Sprint3Fixture.coffeeItemId),
        itemNameSnapshot: 'ضيافة قهوة',
        unitPricePiasters: 0,
        qty: 1,
        totalPiasters: 0,
      ),
    );
    final SettlementResult freeRes = await fx.settlement.settleSession(
      tenantId: Sprint3Fixture.tenantId,
      sessionId: 's-free',
      split: PaymentSplit.cash(0),
      processedByUserId: Sprint3Fixture.cashierId,
      nowUtc: Sprint3Fixture.t0.add(const Duration(minutes: 10)),
    );
    expect(freeRes.totalPiasters, 0);
    expect(freeRes.cogsPiasters, 500);
    expect(freeRes.journalEntryId, isNotNull);

    await fx.db.operationsDao.insertSession(
      SessionsCompanion.insert(
        id: 's-time-only',
        tenantId: Sprint3Fixture.tenantId,
        gamingDeviceId: 'dev-2',
        gamingDeviceName: 'PS5-2',
        startTimeUtc: Sprint3Fixture.t0,
        hourlyRatePiasters: 6000,
      ),
    );
    final TransferResult toLng = await fx.transfers.transferSessionToLounge(
      tenantId: Sprint3Fixture.tenantId,
      sourceSessionId: 's-time-only',
      mode: RoomToLoungeMode.fullSessionClose,
      processedByUserId: Sprint3Fixture.cashierId,
      nowUtc: Sprint3Fixture.t0.add(const Duration(hours: 1)),
    );
    final List<LoungeInvoiceItemRow> moved = await fx.db.operationsDao
        .listLoungeInvoiceItems(Sprint3Fixture.tenantId, toLng.destinationId);

    await fx.db.operationsDao.insertSession(
      SessionsCompanion.insert(
        id: 's-target',
        tenantId: Sprint3Fixture.tenantId,
        gamingDeviceId: 'dev-1',
        gamingDeviceName: 'PS5-1',
        startTimeUtc: Sprint3Fixture.t0,
        hourlyRatePiasters: 6000,
      ),
    );
    await expectLater(
      () => fx.transfers.transferLoungeToSession(
        tenantId: Sprint3Fixture.tenantId,
        sourceLoungeInvoiceId: toLng.destinationId,
        targetSessionId: 's-target',
        selectedItemIds: <String>{moved.first.id},
        processedByUserId: Sprint3Fixture.cashierId,
      ),
      throwsA(isA<AccountingException>().having((e) => e.code, 'code', 'CANNOT_TRANSFER_ROOM_TIME')),
    );
    await expectLater(
      () => fx.transfers.transferLoungeToSession(
        tenantId: Sprint3Fixture.tenantId,
        sourceLoungeInvoiceId: toLng.destinationId,
        targetSessionId: 's-target',
        selectedItemIds: const <String>{'non-existent-id'},
        processedByUserId: Sprint3Fixture.cashierId,
      ),
      throwsA(isA<AccountingException>().having((e) => e.code, 'code', 'NO_ITEMS_TO_TRANSFER')),
    );

    await fx.db.operationsDao.insertLoungeInvoiceItem(
      LoungeInvoiceItemsCompanion.insert(
        id: 'l-drink',
        tenantId: Sprint3Fixture.tenantId,
        loungeInvoiceId: toLng.destinationId,
        menuItemId: const drift.Value<String?>(Sprint3Fixture.coffeeItemId),
        itemNameSnapshot: 'قهوة تركي',
        unitPricePiasters: 2500,
        qty: 1,
        totalPiasters: 2500,
      ),
    );
    await fx.transfers.transferLoungeToCustomer(
      tenantId: Sprint3Fixture.tenantId,
      loungeInvoiceId: toLng.destinationId,
      customerId: Sprint3Fixture.customerId,
      processedByUserId: Sprint3Fixture.cashierId,
      nowUtc: Sprint3Fixture.t0.add(const Duration(hours: 1, minutes: 5)),
    );
    final List<CustomerLedgerRow> ledger = await fx.db.accountingDao
        .getCustomerLedgerHistory(Sprint3Fixture.tenantId, Sprint3Fixture.customerId);
    expect(
      ledger.map((CustomerLedgerRow l) => l.entryType),
      containsAll(<String>['debt_session', 'debt_lounge']),
    );
  });

  test('Direct debt modifiersJson, stocktake entryKind, WAC restore on purchase void, and salary void', () async {
    final CustomerDebtResult debt = await fx.customerAccounts.addOrderDebtToCustomer(
      tenantId: Sprint3Fixture.tenantId,
      customerId: Sprint3Fixture.customerId,
      menuItemId: Sprint3Fixture.coffeeItemId,
      qty: 1,
      modifiers: const <RecipeModifier>[
        RecipeModifier(
          id: 'extra-coffee',
          name: 'دبل بن',
          rawIngredientId: Sprint3Fixture.coffeeIngId,
          qtyDeltaBaseScaled: 5 * ScaledQty.scale,
        ),
      ],
      processedByUserId: Sprint3Fixture.cashierId,
      nowUtc: Sprint3Fixture.t0,
    );
    final List<LoungeInvoiceItemRow> items = await fx.db.operationsDao
        .listLoungeInvoiceItems(Sprint3Fixture.tenantId, debt.loungeInvoiceId);
    expect(jsonDecode(items.first.modifiersJson), hasLength(1));
    expect(
      (await fx.db.inventoryDao.getIngredient(Sprint3Fixture.tenantId, Sprint3Fixture.coffeeIngId))!
          .currentQty,
      985 * ScaledQty.scale,
    );

    await expectLater(
      () => fx.inventory.adjustStocktake(
        tenantId: Sprint3Fixture.tenantId,
        rawIngredientId: Sprint3Fixture.coffeeIngId,
        countedBaseQty: ScaledQty.parse('-1'),
        processedByUserId: Sprint3Fixture.cashierId,
      ),
      throwsA(isA<AccountingException>().having((e) => e.code, 'code', 'INVALID_QTY')),
    );
    final StocktakeResult st = await fx.inventory.adjustStocktake(
      tenantId: Sprint3Fixture.tenantId,
      rawIngredientId: Sprint3Fixture.coffeeIngId,
      countedBaseQty: ScaledQty.fromInt(980),
      processedByUserId: Sprint3Fixture.cashierId,
      occurredAtUtc: Sprint3Fixture.t0,
    );
    expect(st.qtyDeltaScaled, -5 * ScaledQty.scale);
    final JournalEntryRow stEntry = await (fx.db.select(fx.db.journalEntries)
          ..where((t) => t.entryKind.equals('stocktake_adjust')))
        .getSingle();
    expect(stEntry.entryKind, 'stocktake_adjust');

    final int wacBefore = (await fx.db.inventoryDao.getIngredient(
      Sprint3Fixture.tenantId,
      Sprint3Fixture.coffeeIngId,
    ))!
        .wacCostPiastersPerUnit;
    await fx.inventory.purchaseIngredient(
      tenantId: Sprint3Fixture.tenantId,
      rawIngredientId: Sprint3Fixture.coffeeIngId,
      inputQty: ScaledQty.fromInt(200),
      inputUnit: 'g',
      totalCostPiasters: 30000,
      sourceEntityType: 'expense',
      sourceEntityId: 'exp-buy',
      processedByUserId: Sprint3Fixture.cashierId,
      occurredAtUtc: Sprint3Fixture.t0,
    );
    final JournalEntryRow expJ = await (fx.db.select(fx.db.journalEntries)
          ..where((t) => t.sourceEntityId.equals('exp-buy')))
        .getSingle();
    await fx.db.accountingDao.insertExpense(
      ExpensesCompanion.insert(
        id: 'exp-buy',
        tenantId: Sprint3Fixture.tenantId,
        category: 'goods',
        amountPiasters: 30000,
        rawIngredientId: const drift.Value<String?>(Sprint3Fixture.coffeeIngId),
        processedByUserId: Sprint3Fixture.cashierId,
        occurredAt: drift.Value<DateTime>(Sprint3Fixture.t0),
      ),
    );
    await fx.voucherReversal.voidExpense(
      tenantId: Sprint3Fixture.tenantId,
      expenseId: 'exp-buy',
      journalEntryId: expJ.id,
      processedByUserId: Sprint3Fixture.cashierId,
      reason: 'خطأ فاتورة مورد',
      nowUtc: Sprint3Fixture.t0,
    );
    final RawIngredientRow afterVoid = (await fx.db.inventoryDao.getIngredient(
      Sprint3Fixture.tenantId,
      Sprint3Fixture.coffeeIngId,
    ))!;
    expect(afterVoid.currentQty, 980 * ScaledQty.scale);
    // Allow ±1 scaled sub-unit (1/10,000 piaster) integer rounding delta on WAC restore.
    expect(afterVoid.wacCostPiastersPerUnit, closeTo(wacBefore, 1));

    final String salJ = await fx.posting.postEntry(
      tenantId: Sprint3Fixture.tenantId,
      entryKind: 'salary_withdrawal',
      sourceEntityType: 'salary_record',
      sourceEntityId: 'sal-1',
      processedByUserId: Sprint3Fixture.cashierId,
      postedAtUtc: Sprint3Fixture.t0,
      lines: const <JournalLineDraft>[
        JournalLineDraft(accountCode: LedgerAccountCodes.salaries, amountPiasters: 10000),
        JournalLineDraft(accountCode: LedgerAccountCodes.cashDrawer, amountPiasters: -10000),
      ],
    );
    await fx.db.accountingDao.insertSalaryRecord(
      SalaryRecordsCompanion.insert(
        id: 'sal-1',
        tenantId: Sprint3Fixture.tenantId,
        employeeUserId: Sprint3Fixture.cashierId,
        recordType: 'withdrawal',
        amountPiasters: 10000,
        processedByUserId: Sprint3Fixture.cashierId,
      ),
    );
    await fx.voucherReversal.voidSalaryRecord(
      tenantId: Sprint3Fixture.tenantId,
      salaryRecordId: 'sal-1',
      journalEntryId: salJ,
      processedByUserId: Sprint3Fixture.cashierId,
      reason: 'خطأ صرف سلفة',
      nowUtc: Sprint3Fixture.t0,
    );
    expect(
      (await fx.db.accountingDao.getSalaryRecord(Sprint3Fixture.tenantId, 'sal-1'))!.isVoided,
      isTrue,
    );
  });
}
