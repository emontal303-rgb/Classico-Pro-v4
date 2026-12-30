import 'dart:io';

import 'package:classico_pro/core/accounting/ledger_account_codes.dart';
import 'package:classico_pro/core/accounting/posting_service.dart';
import 'package:classico_pro/core/archive/archive_models.dart';
import 'package:classico_pro/core/archive/archive_query_service.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/printing/report_excel_builder.dart';
import 'package:classico_pro/core/printing/report_pdf_builder.dart';
import 'package:classico_pro/core/security/rbac_catalog.dart';
import 'package:classico_pro/core/settings/analytics_service.dart';
import 'package:classico_pro/core/settings/reports_service.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

void main() {
  late AppDatabase db;
  late PostingService posting;
  const String tenantId = 't-s6';
  const String branchId = 'b-s6';
  const String adminId = 'u-admin';
  const String cashierId = 'u-cashier';
  const String devId = 'd-ps1';

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    posting = PostingService(db);
    final DateTime now = DateTime.utc(2026, 12, 15, 12, 0);
    await db.into(db.tenants).insert(
      TenantsCompanion.insert(
        id: tenantId,
        businessName: const Value<String>('Classico Test'),
        masterDeviceSerial: 'CP-WIN-TEST-0001',
        createdAt: Value<DateTime>(now),
        updatedAt: Value<DateTime>(now),
      ),
    );
    await db.into(db.branches).insert(
      BranchesCompanion.insert(
        id: branchId,
        tenantId: tenantId,
        name: 'الفرع الرئيسي',
        isMain: const Value<bool>(true),
        createdAt: Value<DateTime>(now),
        updatedAt: Value<DateTime>(now),
      ),
    );
    await db.into(db.users).insert(
      UsersCompanion.insert(
        id: adminId,
        tenantId: tenantId,
        branchId: const Value<String?>(branchId),
        username: 'admin',
        displayName: const Value<String>('أحمد المدير'),
        passwordHash: 'hashed-admin',
        role: const Value<String>('admin'),
        isProtectedAdmin: const Value<bool>(true),
        createdAt: Value<DateTime>(now),
        updatedAt: Value<DateTime>(now),
      ),
    );
    await db.into(db.users).insert(
      UsersCompanion.insert(
        id: cashierId,
        tenantId: tenantId,
        branchId: const Value<String?>(branchId),
        username: 'cashier1',
        displayName: const Value<String>('كريم كاشير'),
        passwordHash: 'hashed-cashier',
        role: const Value<String>('cashier'),
        createdAt: Value<DateTime>(now),
        updatedAt: Value<DateTime>(now),
      ),
    );
    await db.into(db.gamingDevices).insert(
      GamingDevicesCompanion.insert(
        id: devId,
        tenantId: tenantId,
        branchId: const Value<String?>(branchId),
        name: 'PS5 #1',
        category: const Value<String>('playstation'),
        hourlyRatePiasters: const Value<int>(6000),
        createdAt: Value<DateTime>(now),
        updatedAt: Value<DateTime>(now),
      ),
    );
    await posting.ensureDefaultAccounts(tenantId);
  });

  tearDown(() async => db.close());

  test('RBAC catalog includes archive_tournaments and cascades cleanly', () {
    expect(RbacCatalog.allKeys, contains('archive_tournaments'));
    expect(RbacCatalog.parentOf('archive_tournaments'), 'archive');
    final Map<String, AccessLevel> raised = RbacCatalog.applyCascade(
      RbacCatalog.allHidden(),
      'archive_tournaments',
      AccessLevel.full,
    );
    expect(raised['archive'], AccessLevel.view);
    expect(raised['archive_tournaments'], AccessLevel.full);
  });

  test('Archive Keyset pagination has zero duplicates & unified actor filter', () async {
    final DateTime base = DateTime.utc(2026, 12, 10, 10, 0);
    for (int i = 0; i < 65; i++) {
      final DateTime ts = base.add(Duration(minutes: i));
      await db.into(db.sessions).insert(
        SessionsCompanion.insert(
          id: 's-${i.toString().padLeft(3, '0')}',
          tenantId: tenantId,
          branchId: const Value<String?>(branchId),
          gamingDeviceId: devId,
          gamingDeviceName: 'PS5 #1',
          pricingTypeName: const Value<String>('PS5 Single'),
          status: const Value<String>('closed'),
          startTimeUtc: ts,
          endTimeUtc: Value<DateTime?>(ts.add(const Duration(hours: 1))),
          usedSeconds: const Value<int>(3600),
          hourlyRatePiasters: 6000,
          timeCostPiasters: const Value<int>(6000),
          totalPiasters: const Value<int>(6000),
          paymentStatus: const Value<String>('cash'),
          processedByUserId: Value<String?>(i.isEven ? adminId : cashierId),
          createdAt: Value<DateTime>(ts),
          updatedAt: Value<DateTime>(ts),
        ),
      );
    }

    final ArchiveQueryService query = ArchiveQueryService(db);
    final p1 = await query.fetchPage(
      tenantId: tenantId,
      tab: ArchiveTab.devices,
      filter: const ArchiveFilter(),
      pageSize: 30,
    );
    expect(p1.items.length, 30);
    expect(p1.hasMore, isTrue);

    final p2 = await query.fetchPage(
      tenantId: tenantId,
      tab: ArchiveTab.devices,
      filter: const ArchiveFilter(),
      cursor: p1.nextCursor,
      pageSize: 30,
    );
    expect(p2.items.length, 30);
    expect(p2.hasMore, isTrue);

    final p3 = await query.fetchPage(
      tenantId: tenantId,
      tab: ArchiveTab.devices,
      filter: const ArchiveFilter(),
      cursor: p2.nextCursor,
      pageSize: 30,
    );
    expect(p3.items.length, 5);
    expect(p3.hasMore, isFalse);

    final Set<String> allIds = <String>{
      ...p1.items.map((e) => e.id),
      ...p2.items.map((e) => e.id),
      ...p3.items.map((e) => e.id),
    };
    expect(allIds.length, 65);

    // Unified staff filter strictly matches processed_by_user_id.
    final filtered = await query.fetchPage(
      tenantId: tenantId,
      tab: ArchiveTab.devices,
      filter: const ArchiveFilter(staffUserId: cashierId),
      pageSize: 100,
    );
    expect(filtered.items.length, 32);
  });

  test('Reports & BI analytics compute exact net profit, single-item & PDF/Excel', () async {
    final DateTime when = DateTime.utc(2026, 12, 14, 15, 0);
    await db.into(db.sessions).insert(
      SessionsCompanion.insert(
        id: 'sess-1',
        tenantId: tenantId,
        branchId: const Value<String?>(branchId),
        gamingDeviceId: devId,
        gamingDeviceName: 'PS5 #1',
        pricingTypeName: const Value<String>('PS5 Multi'),
        status: const Value<String>('closed'),
        startTimeUtc: when,
        endTimeUtc: Value<DateTime?>(when.add(const Duration(hours: 1))),
        usedSeconds: const Value<int>(3600),
        hourlyRatePiasters: 8000,
        timeCostPiasters: const Value<int>(8000),
        ordersTotalPiasters: const Value<int>(2500),
        totalPiasters: const Value<int>(10500),
        paymentStatus: const Value<String>('cash'),
        processedByUserId: const Value<String?>(cashierId),
        createdAt: Value<DateTime>(when),
        updatedAt: Value<DateTime>(when),
      ),
    );
    await db.into(db.sessionOrders).insert(
      SessionOrdersCompanion.insert(
        id: 'so-1',
        tenantId: tenantId,
        sessionId: 'sess-1',
        itemNameSnapshot: 'قهوة تركي',
        unitPricePiasters: 2500,
        qty: 1,
        totalPiasters: 2500,
        createdAt: Value<DateTime>(when),
        updatedAt: Value<DateTime>(when),
      ),
    );
    await posting.postEntry(
      tenantId: tenantId,
      branchId: branchId,
      entryKind: 'session_sale',
      processedByUserId: cashierId,
      sourceEntityType: 'session',
      sourceEntityId: 'sess-1',
      postedAtUtc: when,
      lines: const <JournalLineDraft>[
        JournalLineDraft(accountCode: LedgerAccountCodes.cashDrawer, amountPiasters: 10500),
        JournalLineDraft(accountCode: LedgerAccountCodes.psRevenue, amountPiasters: -8000),
        JournalLineDraft(accountCode: LedgerAccountCodes.cafeRevenue, amountPiasters: -2500),
      ],
    );
    await posting.postEntry(
      tenantId: tenantId,
      branchId: branchId,
      entryKind: 'expense',
      processedByUserId: adminId,
      postedAtUtc: when,
      lines: const <JournalLineDraft>[
        JournalLineDraft(accountCode: LedgerAccountCodes.operatingExpenses, amountPiasters: 3000),
        JournalLineDraft(accountCode: LedgerAccountCodes.cashDrawer, amountPiasters: -3000),
      ],
    );

    final ReportsService reports = ReportsService(db);
    final res = await reports.computeReport(
      tenantId: tenantId,
      filter: ReportFilter(
        fromUtc: DateTime.utc(2026, 12, 1),
        toUtc: DateTime.utc(2026, 12, 31),
      ),
    );
    expect(res.psRevenuePiasters, 8000);
    expect(res.loungeRevenuePiasters, 2500);
    expect(res.expensesPiasters, 3000);
    expect(res.netProfitPiasters, 7500);

    final AnalyticsService bi = AnalyticsService(db);
    final snap = await bi.loadAnalytics(
      tenantId: tenantId,
      fromUtc: DateTime.utc(2026, 12, 1),
      toUtc: DateTime.utc(2026, 12, 31),
      selectedItemName: 'قهوة تركي',
    );
    expect(snap.netProfitPiasters, 7500);
    expect(snap.singleItemInquiry?.totalQty, 1);
    expect(snap.singleItemInquiry?.psQty, 1);
    expect(snap.peakHours.length, 24);

    // Verify B&W PDF & Isolate Excel exports produce real non-empty bytes.
    final Uint8List xlsx = await ReportExcelBuilder.buildWorkbookBytes(
      reports.toExcelPayload(businessName: 'Classico Test', result: res),
    );
    expect(xlsx.length, greaterThan(500));

    final Uint8List fontBytes = File('assets/fonts/Cairo-Regular.ttf').readAsBytesSync();
    final Uint8List boldBytes = File('assets/fonts/Cairo-Bold.ttf').readAsBytesSync();
    final Uint8List pdfBytes = await ReportPdfBuilder.buildReportPdf(
      doc: reports.toPdfDocument(businessName: 'Classico Test', result: res),
      regularFont: pw.Font.ttf(fontBytes.buffer.asByteData()),
      boldFont: pw.Font.ttf(boldBytes.buffer.asByteData()),
    );
    expect(pdfBytes.length, greaterThan(1000));
  });
}
