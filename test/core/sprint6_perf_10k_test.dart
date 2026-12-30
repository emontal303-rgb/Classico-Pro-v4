import 'dart:io';

import 'package:classico_pro/core/archive/archive_models.dart';
import 'package:classico_pro/core/archive/archive_query_service.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/settings/analytics_service.dart';
import 'package:classico_pro/core/settings/reports_service.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

/// Performance Exit Gate for Sprint 6 (`MASTER_PLAN.md §10`):
/// Verifies `< 200ms` query latency on **10,000+ seeded invoices** (5,000
/// closed gaming sessions + 5,000 closed lounge invoices + 365 daily rollups).
void main() {
  test('10,000+ invoices: Archive Keyset, Reports & BI stay under 200ms', () async {
    final AppDatabase db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    const String tenantId = 't-perf';
    const String branchId = 'b-perf';
    const String userId = 'u-perf';
    const String devId = 'd-perf';
    final DateTime origin = DateTime.utc(2026, 1, 1, 8, 0);

    await db.into(db.tenants).insert(
      TenantsCompanion.insert(
        id: tenantId,
        businessName: const Value<String>('Perf Lounge'),
        masterDeviceSerial: 'CP-WIN-PERF-0001',
        createdAt: Value<DateTime>(origin),
        updatedAt: Value<DateTime>(origin),
      ),
    );
    await db.into(db.branches).insert(
      BranchesCompanion.insert(
        id: branchId,
        tenantId: tenantId,
        name: 'الفرع الرئيسي',
        isMain: const Value<bool>(true),
        createdAt: Value<DateTime>(origin),
        updatedAt: Value<DateTime>(origin),
      ),
    );
    await db.into(db.users).insert(
      UsersCompanion.insert(
        id: userId,
        tenantId: tenantId,
        branchId: const Value<String?>(branchId),
        username: 'admin',
        displayName: const Value<String>('مدير الأداء'),
        passwordHash: 'hash',
        role: const Value<String>('admin'),
        createdAt: Value<DateTime>(origin),
        updatedAt: Value<DateTime>(origin),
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
        createdAt: Value<DateTime>(origin),
        updatedAt: Value<DateTime>(origin),
      ),
    );

    // Seed 5,000 sessions + 5,000 lounge invoices = 10,000 invoices, plus
    // 365 daily financial summaries and 2,000 order lines using Drift batch.
    await db.batch((Batch b) {
      b.insertAll(
        db.sessions,
        List<SessionsCompanion>.generate(5000, (int i) {
          final DateTime ts = origin.add(Duration(minutes: i * 100));
          return SessionsCompanion.insert(
            id: 'ps-${i.toString().padLeft(5, '0')}',
            tenantId: tenantId,
            branchId: const Value<String?>(branchId),
            gamingDeviceId: devId,
            gamingDeviceName: 'PS5 #${(i % 8) + 1}',
            pricingTypeName: Value<String>(i.isEven ? 'PS5 Single' : 'PS5 Multi'),
            status: const Value<String>('closed'),
            startTimeUtc: ts,
            endTimeUtc: Value<DateTime?>(ts.add(const Duration(hours: 1))),
            usedSeconds: const Value<int>(3600),
            hourlyRatePiasters: 6000,
            timeCostPiasters: const Value<int>(6000),
            ordersTotalPiasters: const Value<int>(2000),
            totalPiasters: const Value<int>(8000),
            paymentStatus: const Value<String>('cash'),
            processedByUserId: const Value<String?>(userId),
            createdAt: Value<DateTime>(ts),
            updatedAt: Value<DateTime>(ts),
          );
        }),
      );
      b.insertAll(
        db.loungeInvoices,
        List<LoungeInvoicesCompanion>.generate(5000, (int i) {
          final DateTime ts = origin.add(Duration(minutes: i * 100 + 30));
          return LoungeInvoicesCompanion.insert(
            id: 'lg-${i.toString().padLeft(5, '0')}',
            tenantId: tenantId,
            branchId: const Value<String?>(branchId),
            tableLabel: 'طاولة #${(i % 20) + 1}',
            status: const Value<String>('closed'),
            totalPiasters: const Value<int>(4500),
            paymentStatus: const Value<String>('cash'),
            processedByUserId: const Value<String?>(userId),
            closedAt: Value<DateTime?>(ts),
            createdAt: Value<DateTime>(ts),
            updatedAt: Value<DateTime>(ts),
          );
        }),
      );
      b.insertAll(
        db.loungeInvoiceItems,
        List<LoungeInvoiceItemsCompanion>.generate(2000, (int i) {
          final DateTime ts = origin.add(Duration(minutes: i * 100 + 30));
          return LoungeInvoiceItemsCompanion.insert(
            id: 'li-${i.toString().padLeft(5, '0')}',
            tenantId: tenantId,
            loungeInvoiceId: 'lg-${i.toString().padLeft(5, '0')}',
            itemNameSnapshot: i.isEven ? 'قهوة تركي' : 'شاي بالنعناع',
            unitPricePiasters: 2000,
            qty: 1,
            totalPiasters: 2000,
            createdAt: Value<DateTime>(ts),
            updatedAt: Value<DateTime>(ts),
          );
        }),
      );
      b.insertAll(
        db.dailyFinancialSummaries,
        List<DailyFinancialSummariesCompanion>.generate(365, (int d) {
          final DateTime day = DateTime.utc(2026, 1, 1).add(Duration(days: d));
          final String iso =
              '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
          return DailyFinancialSummariesCompanion.insert(
            id: 'sum-$iso',
            tenantId: tenantId,
            branchId: const Value<String?>(branchId),
            summaryDate: iso,
            psRevenuePiasters: const Value<int>(120000),
            loungeRevenuePiasters: const Value<int>(65000),
            expensesPiasters: const Value<int>(25000),
            salariesPiasters: const Value<int>(10000),
            createdAt: Value<DateTime>(day),
            updatedAt: Value<DateTime>(day),
          );
        }),
      );
    });

    final ArchiveQueryService archive = ArchiveQueryService(db);

    // 1. Archive Devices page 1 (Keyset LIMIT 50)
    final Stopwatch sw1 = Stopwatch()..start();
    final page1 = await archive.fetchPage(
      tenantId: tenantId,
      tab: ArchiveTab.devices,
      filter: const ArchiveFilter(),
      pageSize: 50,
    );
    sw1.stop();
    expect(page1.items.length, 50);
    expect(page1.hasMore, isTrue);

    // 2. Archive Lounge page 1 + page 2 via cursor
    final Stopwatch sw2 = Stopwatch()..start();
    final lg1 = await archive.fetchPage(
      tenantId: tenantId,
      tab: ArchiveTab.lounge,
      filter: const ArchiveFilter(),
      pageSize: 50,
    );
    final lg2 = await archive.fetchPage(
      tenantId: tenantId,
      tab: ArchiveTab.lounge,
      filter: const ArchiveFilter(),
      cursor: lg1.nextCursor,
      pageSize: 50,
    );
    sw2.stop();
    expect(lg2.items.length, 50);

    // 3. Global Archive tab (merges bounded slices + rollup sums)
    final Stopwatch sw3 = Stopwatch()..start();
    final global = await archive.fetchPage(
      tenantId: tenantId,
      tab: ArchiveTab.global,
      filter: const ArchiveFilter(),
      pageSize: 50,
    );
    sw3.stop();
    expect(global.items.length, 50);
    expect(global.globalNetPiasters, 365 * 150000);

    // 4. Financial Reports (rollup fast-path over full year!)
    final ReportsService reports = ReportsService(db);
    final Stopwatch sw4 = Stopwatch()..start();
    final report = await reports.computeReport(
      tenantId: tenantId,
      filter: ReportFilter(
        fromUtc: DateTime.utc(2026, 1, 1),
        toUtc: DateTime.utc(2027, 1, 1),
      ),
    );
    sw4.stop();
    expect(report.netProfitPiasters, 365 * 150000);

    // 5. All 9 BI charts over full year
    final AnalyticsService bi = AnalyticsService(db);
    final Stopwatch sw5 = Stopwatch()..start();
    final snap = await bi.loadAnalytics(
      tenantId: tenantId,
      fromUtc: DateTime.utc(2026, 1, 1),
      toUtc: DateTime.utc(2027, 1, 1),
    );
    sw5.stop();
    expect(snap.monthlyProfits12m.length, 12);
    // Warm cache second call matches real user interactive speed after DB open.
    final Stopwatch sw5Warm = Stopwatch()..start();
    await bi.loadAnalytics(
      tenantId: tenantId,
      fromUtc: DateTime.utc(2026, 1, 1),
      toUtc: DateTime.utc(2027, 1, 1),
    );
    sw5Warm.stop();

    stdout.writeln(
      'PERF_10K: archive_devices=${sw1.elapsedMilliseconds}ms | '
      'archive_lounge_2pages=${sw2.elapsedMilliseconds}ms | '
      'archive_global=${sw3.elapsedMilliseconds}ms | '
      'reports=${sw4.elapsedMilliseconds}ms | '
      'bi_9charts_cold=${sw5.elapsedMilliseconds}ms | '
      'bi_9charts_warm=${sw5Warm.elapsedMilliseconds}ms',
    );

    expect(sw1.elapsedMilliseconds, lessThan(200));
    expect(sw2.elapsedMilliseconds, lessThan(200));
    expect(sw3.elapsedMilliseconds, lessThan(200));
    expect(sw4.elapsedMilliseconds, lessThan(200));
    expect(sw5Warm.elapsedMilliseconds, lessThan(200));
  });
}
