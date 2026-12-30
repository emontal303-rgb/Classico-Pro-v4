import 'package:classico_pro/core/archive/archive_detail_loader.dart';
import 'package:classico_pro/core/archive/archive_models.dart';
import 'package:classico_pro/core/archive/archive_query_service.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/operations/operations_providers.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

export 'package:classico_pro/core/archive/archive_models.dart';

/// Manages the 7-tab Archive with persisted active tab, Keyset cursor paging,
/// branch-scope integration, detail inspection, and admin-only reversals.
class ArchiveController extends Notifier<ArchiveState> {
  static const String _metaActiveTabKey = 'archive_active_tab';

  @override
  ArchiveState build() => const ArchiveState();

  AppDatabase get _db => ref.read(appDatabaseProvider);
  StaffSession? get _staff => ref.read(activeStaffSessionProvider);
  ArchiveQueryService get _query => ArchiveQueryService(_db);
  ArchiveDetailLoader get _details => ArchiveDetailLoader(_db);

  Future<void> hydrate({String? branchScopeId}) async {
    final StaffSession? staff = _staff;
    if (staff == null) return;
    final CacheMetaRow? savedTab = await (_db.select(
      _db.cacheMeta,
    )..where(($CacheMetaTable t) => t.key.equals(_metaActiveTabKey))).getSingleOrNull();
    final ArchiveTab tab = ArchiveTab.fromName(savedTab?.value);
    final Map<String, String> staffMap = await loadStaffNameMap(_db, staff.tenantId);
    final List<DevicePricingTypeRow> pricing = await _db.operationsDao
        .listPricingTypes(staff.tenantId);

    state = state.copyWith(
      activeTab: tab,
      filter: state.filter.copyWith(
        branchId: branchScopeId,
        clearBranch: branchScopeId == null,
      ),
      staffOptions: staffMap.entries
          .map((MapEntry<String, String> e) => (id: e.key, label: e.value))
          .toList(growable: false),
      pricingGroupOptions: pricing
          .map((DevicePricingTypeRow p) => p.name)
          .toSet()
          .toList(growable: false),
    );
    await loadFirstPage();
  }

  Future<void> setTab(ArchiveTab tab) async {
    state = state.copyWith(
      activeTab: tab,
      items: const <ArchiveItemVm>[],
      hasMore: false,
      clearCursor: true,
      clearError: true,
    );
    await _db.into(_db.cacheMeta).insertOnConflictUpdate(
      CacheMetaCompanion.insert(
        key: _metaActiveTabKey,
        value: tab.name,
        updatedAt: Value<DateTime>(DateTime.now().toUtc()),
      ),
    );
    await loadFirstPage();
  }

  Future<void> applyFilter(ArchiveFilter nextFilter) async {
    state = state.copyWith(filter: nextFilter, clearCursor: true);
    await loadFirstPage();
  }

  Future<void> syncBranchScope(String? branchId) async {
    if (state.filter.branchId == branchId) return;
    await applyFilter(
      state.filter.copyWith(
        branchId: branchId,
        clearBranch: branchId == null,
      ),
    );
  }

  Future<void> resetFilters() async {
    await applyFilter(
      ArchiveFilter(branchId: state.filter.branchId),
    );
  }

  Future<void> loadFirstPage({int pageSize = 50}) async {
    final StaffSession? staff = _staff;
    if (staff == null) return;
    state = state.copyWith(
      isLoading: true,
      clearError: true,
      clearCursor: true,
    );
    final Stopwatch sw = Stopwatch()..start();
    try {
      final ArchivePageResult page = await _query.fetchPage(
        tenantId: staff.tenantId,
        tab: state.activeTab,
        filter: state.filter,
        pageSize: pageSize,
      );
      sw.stop();
      if (!ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        items: page.items,
        hasMore: page.hasMore,
        nextCursor: page.nextCursor,
        queryElapsedMs: sw.elapsedMilliseconds,
        globalInPiasters: page.globalInPiasters ?? state.globalInPiasters,
        globalOutPiasters: page.globalOutPiasters ?? state.globalOutPiasters,
        globalNetPiasters: page.globalNetPiasters ?? state.globalNetPiasters,
      );
    } on Exception catch (e) {
      sw.stop();
      if (!ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'تعذر تحميل الأرشيف: $e',
      );
    }
  }

  Future<void> loadMore({int pageSize = 50}) async {
    final StaffSession? staff = _staff;
    final ArchiveKeysetCursor? cursor = state.nextCursor;
    if (staff == null || !state.hasMore || cursor == null || state.isLoadingMore) {
      return;
    }
    state = state.copyWith(isLoadingMore: true, clearError: true);
    final Stopwatch sw = Stopwatch()..start();
    try {
      final ArchivePageResult page = await _query.fetchPage(
        tenantId: staff.tenantId,
        tab: state.activeTab,
        filter: state.filter,
        cursor: cursor,
        pageSize: pageSize,
      );
      sw.stop();
      if (!ref.mounted) return;
      state = state.copyWith(
        isLoadingMore: false,
        items: <ArchiveItemVm>[...state.items, ...page.items],
        hasMore: page.hasMore,
        nextCursor: page.nextCursor,
        clearCursor: page.nextCursor == null,
        queryElapsedMs: sw.elapsedMilliseconds,
      );
    } on Exception catch (e) {
      sw.stop();
      if (!ref.mounted) return;
      state = state.copyWith(
        isLoadingMore: false,
        errorMessage: 'تعذر تحميل المزيد: $e',
      );
    }
  }

  Future<ArchiveDetailVm> loadDetail(ArchiveItemVm item) async {
    final StaffSession? staff = _staff;
    if (staff == null) {
      throw StateError('No active staff session.');
    }
    return _details.loadDetail(staff.tenantId, item);
  }

  /// Admin-only append-only reversal. Never deletes history rows.
  Future<String?> reverseItem({
    required ArchiveItemVm item,
    required String reason,
  }) async {
    final StaffSession? staff = _staff;
    if (staff == null || !staff.isAdmin) {
      return 'الإلغاء بقيد عكسي متاح للمدير فقط.';
    }
    final String cleanReason = reason.trim().isEmpty
        ? 'إلغاء من الأرشيف'
        : reason.trim();
    try {
      final String? expectedSourceType = switch (item.tab) {
        ArchiveTab.expenses => 'expense',
        ArchiveTab.salaries => 'salary_record',
        ArchiveTab.devices => 'session',
        ArchiveTab.lounge => 'lounge_invoice',
        _ => null,
      };
      if (expectedSourceType == null) {
        return 'هذا السجل يُعكس من شاشة الحساب الخاصة به لضمان تطابق الدفتر.';
      }

      final JournalEntryRow? origJ =
          await (_db.select(_db.journalEntries)
                ..where(
                  ($JournalEntriesTable t) =>
                      t.tenantId.equals(staff.tenantId) &
                      t.sourceEntityType.equals(expectedSourceType) &
                      t.sourceEntityId.equals(item.id) &
                      t.entryKind.isNotIn(const <String>['reversal']),
                )
                ..orderBy(<OrderingTerm Function($JournalEntriesTable)>[
                  ($JournalEntriesTable t) => OrderingTerm.desc(t.postedAt),
                ])
                ..limit(1))
              .getSingleOrNull();

      if (origJ == null) {
        return 'لم يُعثر على القيد المحاسبي الأصلي المرتبط بهذا السجل.';
      }

      // Collect non-reversed customer_ledger debt rows linked to credit/split sales.
      final List<CustomerLedgerRow> linkedDebts =
          (item.tab == ArchiveTab.devices || item.tab == ArchiveTab.lounge)
          ? await (_db.select(_db.customerLedger)..where(
                  ($CustomerLedgerTable t) =>
                      t.tenantId.equals(staff.tenantId) &
                      t.sourceEntityType.equals(expectedSourceType) &
                      t.sourceEntityId.equals(item.id) &
                      t.entryType.isNotIn(const <String>['reversal']),
                ))
                .get()
          : const <CustomerLedgerRow>[];

      final helper = ref.read(voucherReversalHelperProvider);
      switch (item.tab) {
        case ArchiveTab.expenses:
          await helper.voidExpense(
            tenantId: staff.tenantId,
            expenseId: item.id,
            journalEntryId: origJ.id,
            processedByUserId: staff.userId,
            reason: cleanReason,
          );
        case ArchiveTab.salaries:
          await helper.voidSalaryRecord(
            tenantId: staff.tenantId,
            salaryRecordId: item.id,
            journalEntryId: origJ.id,
            processedByUserId: staff.userId,
            reason: cleanReason,
          );
        case ArchiveTab.devices:
          await helper.voidClosedSession(
            tenantId: staff.tenantId,
            sessionId: item.id,
            journalEntryId: origJ.id,
            processedByUserId: staff.userId,
            reason: cleanReason,
            linkedCustomerLedgerIds: linkedDebts
                .map((CustomerLedgerRow l) => l.id)
                .toList(growable: false),
          );
        case ArchiveTab.lounge:
          await _db.transaction(() async {
            final LoungeInvoiceRow? inv = await _db.operationsDao
                .getLoungeInvoice(staff.tenantId, item.id);
            if (inv == null || inv.status != 'closed') {
              throw StateError('فاتورة الصالة غير مغلقة أو ملغاة مسبقاً.');
            }
            await ref.read(reversalServiceProvider).reverseJournalEntry(
              tenantId: staff.tenantId,
              originalEntryId: origJ.id,
              processedByUserId: staff.userId,
              reason: cleanReason,
            );
            await ref.read(reversalServiceProvider).reverseSourceStockMovements(
              tenantId: staff.tenantId,
              sourceEntityType: 'lounge_invoice',
              sourceEntityId: item.id,
              processedByUserId: staff.userId,
              reason: cleanReason,
            );
            for (final CustomerLedgerRow debt in linkedDebts) {
              await ref.read(reversalServiceProvider).reverseCustomerLedgerEntry(
                tenantId: staff.tenantId,
                originalLedgerId: debt.id,
                processedByUserId: staff.userId,
                reason: cleanReason,
              );
            }
            await _db.operationsDao.updateLoungeInvoice(
              staff.tenantId,
              item.id,
              LoungeInvoicesCompanion(
                status: const Value<String>('voided'),
                paymentStatus: const Value<String>('voided'),
                updatedAt: Value<DateTime>(DateTime.now().toUtc()),
              ),
            );
          });
        case ArchiveTab.customers:
        case ArchiveTab.tournaments:
        case ArchiveTab.global:
          return 'هذا السجل يُعكس من شاشة الحساب الخاصة به لضمان تطابق الدفتر.';
      }
      await loadFirstPage();
      return null;
    } on Exception catch (e) {
      return e.toString();
    }
  }
}

final NotifierProvider<ArchiveController, ArchiveState> archiveProvider =
    NotifierProvider<ArchiveController, ArchiveState>(ArchiveController.new);
