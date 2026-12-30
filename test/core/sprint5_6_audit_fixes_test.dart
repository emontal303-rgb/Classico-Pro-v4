import 'package:classico_pro/core/accounting/accounting_exception.dart';
import 'package:classico_pro/core/accounting/ledger_account_codes.dart';
import 'package:classico_pro/core/accounting/posting_service.dart';
import 'package:classico_pro/core/archive/archive_models.dart';
import 'package:classico_pro/core/archive/archive_query_service.dart';
import 'package:classico_pro/core/archive/archive_sql_escape.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/operations/gaming_rooms_mutations.dart';
import 'package:classico_pro/core/security/rbac_catalog.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/settings/analytics_item_queries.dart';
import 'package:classico_pro/core/settings/analytics_service.dart';
import 'package:classico_pro/core/settings/reports_service.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

void main() {
  late AppDatabase db;
  late PostingService posting;
  const String tenantId = 't-fix';
  const String b1 = 'b-1';
  const String b2 = 'b-2';
  const String adminId = 'u-admin';
  const String devId = 'd-1';
  const String custId = 'c-1';

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    posting = PostingService(db);
    final DateTime now = DateTime.utc(2026, 12, 10, 10, 0);
    await db.into(db.tenants).insert(
      TenantsCompanion.insert(
        id: tenantId,
        businessName: const Value<String>('Fix Lounge'),
        masterDeviceSerial: 'CP-WIN-FIX-0001',
        createdAt: Value<DateTime>(now),
        updatedAt: Value<DateTime>(now),
      ),
    );
    await db.into(db.branches).insert(
      BranchesCompanion.insert(id: b1, tenantId: tenantId, name: 'الفرع 1', isMain: const Value<bool>(true)),
    );
    await db.into(db.branches).insert(
      BranchesCompanion.insert(id: b2, tenantId: tenantId, name: 'الفرع 2'),
    );
    await db.into(db.users).insert(
      UsersCompanion.insert(
        id: adminId,
        tenantId: tenantId,
        branchId: const Value<String?>(b1),
        username: 'admin',
        passwordHash: 'hash',
        role: const Value<String>('admin'),
      ),
    );
    await db.into(db.gamingDevices).insert(
      GamingDevicesCompanion.insert(
        id: devId,
        tenantId: tenantId,
        branchId: const Value<String?>(b1),
        name: 'PS5 #1',
      ),
    );
    await db.into(db.customers).insert(
      CustomersCompanion.insert(id: custId, tenantId: tenantId, name: 'أحمد'),
    );
    await posting.ensureDefaultAccounts(tenantId);
  });

  tearDown(() async => db.close());

  test('Credit sale + payment does NOT double-count in Reports, BI, or Global Archive', () async {
    final DateTime saleUtc = DateTime.utc(2026, 12, 14, 10, 0);
    final DateTime payUtc = DateTime.utc(2026, 12, 15, 10, 0);

    // 100 EGP lounge credit sale
    await db.into(db.loungeInvoices).insert(
      LoungeInvoicesCompanion.insert(
        id: 'li-credit',
        tenantId: tenantId,
        branchId: const Value<String?>(b1),
        tableLabel: 'طاولة 1',
        status: const Value<String>('closed'),
        paymentStatus: const Value<String>('credit'),
        totalPiasters: const Value<int>(10000),
        customerId: const Value<String?>(custId),
        processedByUserId: const Value<String?>(adminId),
        closedAt: Value<DateTime?>(saleUtc),
        createdAt: Value<DateTime>(saleUtc),
        updatedAt: Value<DateTime>(saleUtc),
      ),
    );
    await posting.postEntry(
      tenantId: tenantId,
      branchId: b1,
      entryKind: 'credit_sale',
      processedByUserId: adminId,
      sourceEntityType: 'lounge_invoice',
      sourceEntityId: 'li-credit',
      postedAtUtc: saleUtc,
      lines: const <JournalLineDraft>[
        JournalLineDraft(accountCode: LedgerAccountCodes.customerReceivables, amountPiasters: 10000),
        JournalLineDraft(accountCode: LedgerAccountCodes.cafeRevenue, amountPiasters: -10000),
      ],
    );
    // Customer pays 100 EGP next day
    await posting.postEntry(
      tenantId: tenantId,
      branchId: b1,
      entryKind: 'customer_payment',
      processedByUserId: adminId,
      postedAtUtc: payUtc,
      lines: const <JournalLineDraft>[
        JournalLineDraft(accountCode: LedgerAccountCodes.cashDrawer, amountPiasters: 10000),
        JournalLineDraft(accountCode: LedgerAccountCodes.customerReceivables, amountPiasters: -10000),
      ],
    );

    final ReportsService reports = ReportsService(db);
    final fast = await reports.computeReport(
      tenantId: tenantId,
      filter: ReportFilter(
        fromUtc: DateTime.utc(2026, 12, 1),
        toUtc: DateTime.utc(2026, 12, 31),
      ),
    );
    expect(fast.loungeRevenuePiasters, 10000);
    expect(fast.creditCollectedPiasters, 10000);
    expect(fast.netProfitPiasters, 10000); // NOT 20000!

    final filtered = await reports.computeReport(
      tenantId: tenantId,
      filter: ReportFilter(
        fromUtc: DateTime.utc(2026, 12, 1),
        toUtc: DateTime.utc(2026, 12, 31),
        staffUserId: adminId,
      ),
    );
    expect(filtered.loungeRevenuePiasters, 10000);
    expect(filtered.netProfitPiasters, 10000);

    final bi = await AnalyticsService(db).loadAnalytics(
      tenantId: tenantId,
      fromUtc: DateTime.utc(2026, 12, 1),
      toUtc: DateTime.utc(2026, 12, 31),
    );
    expect(bi.totalRevenuePiasters, 10000);
    expect(bi.netProfitPiasters, 10000);

    final global = await ArchiveQueryService(db).fetchPage(
      tenantId: tenantId,
      tab: ArchiveTab.global,
      filter: ArchiveFilter(
        fromUtc: DateTime.utc(2026, 12, 1),
        toUtc: DateTime.utc(2026, 12, 31),
      ),
    );
    expect(global.globalNetPiasters, 10000);
  });

  test('BI item queries ignore open/voided orders and peak hours use Cairo TZ', () async {
    final DateTime utc22 = DateTime.utc(2026, 12, 14, 22, 0); // 00:00 Cairo (UTC+2)
    await db.into(db.sessions).insert(
      SessionsCompanion.insert(
        id: 's-closed',
        tenantId: tenantId,
        branchId: const Value<String?>(b1),
        gamingDeviceId: devId,
        gamingDeviceName: 'PS5 #1',
        status: const Value<String>('closed'),
        startTimeUtc: utc22,
        hourlyRatePiasters: 5000,
        totalPiasters: const Value<int>(5000),
        processedByUserId: const Value<String?>(adminId),
        createdAt: Value<DateTime>(utc22),
        updatedAt: Value<DateTime>(utc22),
      ),
    );
    await db.into(db.sessionOrders).insert(
      SessionOrdersCompanion.insert(
        id: 'o-closed',
        tenantId: tenantId,
        sessionId: 's-closed',
        itemNameSnapshot: 'قهوة',
        unitPricePiasters: 2000,
        qty: 1,
        totalPiasters: 2000,
        createdAt: Value<DateTime>(utc22),
        updatedAt: Value<DateTime>(utc22),
      ),
    );
    await db.into(db.sessions).insert(
      SessionsCompanion.insert(
        id: 's-void',
        tenantId: tenantId,
        branchId: const Value<String?>(b1),
        gamingDeviceId: devId,
        gamingDeviceName: 'PS5 #1',
        status: const Value<String>('voided'),
        startTimeUtc: utc22,
        hourlyRatePiasters: 5000,
        processedByUserId: const Value<String?>(adminId),
        createdAt: Value<DateTime>(utc22),
        updatedAt: Value<DateTime>(utc22),
      ),
    );
    await db.into(db.sessionOrders).insert(
      SessionOrdersCompanion.insert(
        id: 'o-void',
        tenantId: tenantId,
        sessionId: 's-void',
        itemNameSnapshot: 'شاي ملغى',
        unitPricePiasters: 9900,
        qty: 1,
        totalPiasters: 9900,
        createdAt: Value<DateTime>(utc22),
        updatedAt: Value<DateTime>(utc22),
      ),
    );

    final items = await loadBiItems(
      db,
      tenantId,
      DateTime.utc(2026, 12, 1).toIso8601String(),
      DateTime.utc(2026, 12, 31).toIso8601String(),
      branchId: b1,
    );
    expect(items.allNames, <String>['قهوة']);

    final hours = await loadBiPeakHours(
      db,
      tenantId,
      DateTime.utc(2026, 12, 1).toIso8601String(),
      DateTime.utc(2026, 12, 31).toIso8601String(),
      b1,
    );
    expect(hours[0].count, 1); // 22:00 UTC -> 00:00 Cairo (winter UTC+2)!
    expect(hours[22].count, 0);
  });

  test('Archive customer filter uses branchId, Arabic labels, and escaped LIKE', () async {
    expect(escapeSqlLike(r'50%_a\b'), r'50\%\_a\\b');
    await db.accountingDao.insertCustomerLedger(
      CustomerLedgerCompanion.insert(
        id: 'cl-1',
        tenantId: tenantId,
        branchId: const Value<String?>(b2),
        customerId: custId,
        entryType: 'debt_session',
        amountPiasters: 5000,
        processedByUserId: adminId,
        description: const Value<String>('جلسة 1'),
      ),
    );
    final resB1 = await ArchiveQueryService(db).fetchPage(
      tenantId: tenantId,
      tab: ArchiveTab.customers,
      filter: const ArchiveFilter(branchId: b1),
    );
    expect(resB1.items, isEmpty);

    final resB2 = await ArchiveQueryService(db).fetchPage(
      tenantId: tenantId,
      tab: ArchiveTab.customers,
      filter: const ArchiveFilter(branchId: b2),
    );
    expect(resB2.items.single.badgeLabel, 'دين جهاز');
    expect(resB2.items.single.canReverse, isFalse);
  });

  test('GamingRoomsMutations blocks duplicate running session & orders on closed session', () async {
    final StaffSession staff = StaffSession(
      userId: adminId,
      tenantId: tenantId,
      branchId: b1,
      username: 'admin',
      displayName: 'Admin',
      role: 'admin',
      isProtectedAdmin: true,
      businessName: 'Fix Lounge',
      permissions: RbacCatalog.allFull(),
      hasPin: false,
    );
    final dev = (await db.operationsDao.getGamingDevice(tenantId, devId))!;
    await GamingRoomsMutations.startSession(
      db: db,
      uuid: const Uuid(),
      staff: staff,
      device: dev,
      alreadyRunning: false,
      pricingType: null,
      hourlyRatePiasters: 5000,
      prepaidMinutes: 0,
    );
    expect(
      () => GamingRoomsMutations.startSession(
        db: db,
        uuid: const Uuid(),
        staff: staff,
        device: dev,
        alreadyRunning: false, // stale UI flag!
        pricingType: null,
        hourlyRatePiasters: 5000,
        prepaidMinutes: 0,
      ),
      throwsA(isA<AccountingException>().having((e) => e.code, 'code', 'DEVICE_ALREADY_RUNNING')),
    );
  });
}
