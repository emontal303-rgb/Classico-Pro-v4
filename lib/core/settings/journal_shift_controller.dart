import 'package:classico_pro/core/accounting/ledger_account_codes.dart';
import 'package:classico_pro/core/accounting/posting_service.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/operations/expenses_controller.dart';
import 'package:classico_pro/core/operations/operations_providers.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

class JournalDetailRowVm {
  const JournalDetailRowVm({
    required this.id,
    required this.postedAtUtc,
    required this.kindLabel,
    required this.memo,
    required this.actorName,
    required this.branchName,
    required this.cashDeltaPiasters,
    required this.isInflow,
    required this.entryAmountPiasters,
  });

  final String id;
  final DateTime postedAtUtc;
  final String kindLabel;
  final String memo;
  final String actorName;
  final String branchName;
  final int cashDeltaPiasters;
  final bool isInflow;
  final int entryAmountPiasters;
}

class ShiftJournalState {
  const ShiftJournalState({
    this.isLoading = false,
    this.shiftStartUtc,
    this.runningDevicesCount = 0,
    this.openLoungeCount = 0,
    this.psRevenuePiasters = 0,
    this.loungeRevenuePiasters = 0,
    this.creditCollectedPiasters = 0,
    this.expensesPiasters = 0,
    this.salariesPiasters = 0,
    this.expectedCashPiasters = 0,
    this.instapayNetPiasters = 0,
    this.walletNetPiasters = 0,
    this.creditIssuedPiasters = 0,
    this.rows = const <JournalDetailRowVm>[],
    this.errorMessage,
  });

  final bool isLoading;
  final DateTime? shiftStartUtc;
  final int runningDevicesCount;
  final int openLoungeCount;
  final int psRevenuePiasters;
  final int loungeRevenuePiasters;
  final int creditCollectedPiasters;
  final int expensesPiasters;
  final int salariesPiasters;
  final int expectedCashPiasters;
  final int instapayNetPiasters;
  final int walletNetPiasters;
  final int creditIssuedPiasters;
  final List<JournalDetailRowVm> rows;
  final String? errorMessage;

  int get totalLiquidNetPiasters =>
      expectedCashPiasters + instapayNetPiasters + walletNetPiasters;
  int get totalInPiasters =>
      psRevenuePiasters + loungeRevenuePiasters + creditCollectedPiasters;
  int get totalOutPiasters => expensesPiasters + salariesPiasters;
  int get netPiasters => totalInPiasters - totalOutPiasters;
  bool get hasOpenActivity => runningDevicesCount > 0 || openLoungeCount > 0;

  ShiftJournalState copyWith({
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) => ShiftJournalState(
    isLoading: isLoading ?? this.isLoading,
    shiftStartUtc: shiftStartUtc,
    runningDevicesCount: runningDevicesCount,
    openLoungeCount: openLoungeCount,
    psRevenuePiasters: psRevenuePiasters,
    loungeRevenuePiasters: loungeRevenuePiasters,
    creditCollectedPiasters: creditCollectedPiasters,
    expensesPiasters: expensesPiasters,
    salariesPiasters: salariesPiasters,
    expectedCashPiasters: expectedCashPiasters,
    instapayNetPiasters: instapayNetPiasters,
    walletNetPiasters: walletNetPiasters,
    creditIssuedPiasters: creditIssuedPiasters,
    rows: rows,
    errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
  );
}

class JournalShiftController extends Notifier<ShiftJournalState> {
  static const String _metaShiftStartKey = 'current_shift_started_utc';
  static const Uuid _uuid = Uuid();

  @override
  ShiftJournalState build() => const ShiftJournalState();

  AppDatabase get _db => ref.read(appDatabaseProvider);
  StaffSession? get _staff => ref.read(activeStaffSessionProvider);

  Future<void> refresh({String? branchId}) async {
    final StaffSession? session = _staff;
    if (session == null) return;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final CacheMetaRow? meta = await (_db.select(
        _db.cacheMeta,
      )..where(($CacheMetaTable t) => t.key.equals(_metaShiftStartKey))).getSingleOrNull();
      DateTime shiftStartUtc =
          DateTime.tryParse(meta?.value ?? '')?.toUtc() ??
          DateTime.now().toUtc().subtract(const Duration(hours: 12));
      if (meta == null) {
        final DateTime todayStart = DateTime.now();
        shiftStartUtc = DateTime(
          todayStart.year,
          todayStart.month,
          todayStart.day,
        ).toUtc();
        await _writeShiftStart(shiftStartUtc);
      }

      final String branchSql = branchId != null ? ' AND s.branch_id = ?' : '';
      final QueryRow runRow = await _db
          .customSelect(
            'SELECT COUNT(*) AS cnt FROM sessions s '
            'JOIN gaming_devices d ON d.id = s.gaming_device_id AND d.deleted_at IS NULL '
            "WHERE s.tenant_id = ? AND s.status = 'running' AND s.deleted_at IS NULL$branchSql;",
            variables: <Variable<Object>>[
              Variable.withString(session.tenantId),
              if (branchId != null) Variable.withString(branchId),
            ],
          )
          .getSingle();
      final int runningDevices = runRow.read<int>('cnt');

      final String invBranchSql = branchId != null ? ' AND branch_id = ?' : '';
      final QueryRow openRow = await _db
          .customSelect(
            'SELECT COUNT(*) AS cnt FROM lounge_invoices '
            "WHERE tenant_id = ? AND status = 'open' AND deleted_at IS NULL$invBranchSql;",
            variables: <Variable<Object>>[
              Variable.withString(session.tenantId),
              if (branchId != null) Variable.withString(branchId),
            ],
          )
          .getSingle();
      final int openLounge = openRow.read<int>('cnt');

      final List<LedgerAccountRow> accounts = await _db.accountingDao
          .listAccounts(session.tenantId);
      final Map<String, String> codeById = <String, String>{
        for (final LedgerAccountRow a in accounts) a.id: a.code,
      };
      final Map<String, String> staffNames = await loadStaffNameMap(
        _db,
        session.tenantId,
      );
      final List<BranchRow> branches = await (_db.select(
        _db.branches,
      )..where(($BranchesTable t) => t.tenantId.equals(session.tenantId))).get();
      final Map<String, String> branchNames = <String, String>{
        for (final BranchRow b in branches) b.id: b.name,
      };

      final List<JournalEntryRow> entries =
          await (_db.select(_db.journalEntries)
                ..where(($JournalEntriesTable t) {
                  Expression<bool> p =
                      t.tenantId.equals(session.tenantId) &
                      t.postedAt.isBiggerOrEqualValue(shiftStartUtc);
                  if (branchId != null) {
                    p = p & t.branchId.equals(branchId);
                  }
                  return p;
                })
                ..orderBy(<OrderingTerm Function($JournalEntriesTable)>[
                  ($JournalEntriesTable t) => OrderingTerm.desc(t.postedAt),
                ]))
              .get();

      final List<JournalLineRow> lines = entries.isEmpty
          ? const <JournalLineRow>[]
          : await (_db.select(_db.journalLines)..where(
                  ($JournalLinesTable t) =>
                      t.tenantId.equals(session.tenantId) &
                      t.journalEntryId.isIn(
                        entries.map((JournalEntryRow e) => e.id).toList(),
                      ),
                ))
                .get();
      final Map<String, List<JournalLineRow>> linesByEntry =
          <String, List<JournalLineRow>>{};
      for (final JournalLineRow l in lines) {
        linesByEntry.putIfAbsent(l.journalEntryId, () => <JournalLineRow>[]).add(l);
      }

      int psRev = 0, loungeRev = 0, creditCol = 0, expenses = 0, salaries = 0;
      int expectedCash = 0, instapayNet = 0, walletNet = 0, creditIssued = 0;
      final List<JournalDetailRowVm> detailRows = <JournalDetailRowVm>[];

      for (final JournalEntryRow e in entries) {
        final List<JournalLineRow> eLines = linesByEntry[e.id] ?? const <JournalLineRow>[];
        int cashDelta = 0, entryMag = 0;
        for (final JournalLineRow l in eLines) {
          final String code = codeById[l.accountId] ?? '';
          if (code == LedgerAccountCodes.psRevenue) psRev += -l.amountPiasters;
          if (code == LedgerAccountCodes.cafeRevenue) loungeRev += -l.amountPiasters;
          if (code == LedgerAccountCodes.operatingExpenses) expenses += l.amountPiasters;
          if (code == LedgerAccountCodes.salaries) salaries += l.amountPiasters;
          if (code == LedgerAccountCodes.cashDrawer) { cashDelta += l.amountPiasters; expectedCash += l.amountPiasters; }
          if (code == LedgerAccountCodes.instapay) instapayNet += l.amountPiasters;
          if (code == LedgerAccountCodes.vodafoneCash) walletNet += l.amountPiasters;
          if (code == LedgerAccountCodes.customerReceivables && e.entryKind == 'credit_sale' && l.amountPiasters > 0) creditIssued += l.amountPiasters;
          if (code == LedgerAccountCodes.customerReceivables && e.entryKind == 'customer_payment') creditCol += -l.amountPiasters;
          if (l.amountPiasters > 0) entryMag += l.amountPiasters;
        }
        detailRows.add(
          JournalDetailRowVm(
            id: e.id,
            postedAtUtc: e.postedAt,
            kindLabel: _kindLabel(e.entryKind),
            memo: e.memo.isEmpty ? _kindLabel(e.entryKind) : e.memo,
            actorName: staffNames[e.processedByUserId] ?? '—',
            branchName: branchNames[e.branchId] ?? 'الرئيسي',
            cashDeltaPiasters: cashDelta,
            isInflow: cashDelta >= 0 &&
                e.entryKind != 'expense' &&
                e.entryKind != 'salary_withdrawal' &&
                e.entryKind != 'salary_settlement',
            entryAmountPiasters: cashDelta != 0 ? cashDelta.abs() : entryMag,
          ),
        );
      }

      if (!ref.mounted) return;
      state = ShiftJournalState(
        isLoading: false,
        shiftStartUtc: shiftStartUtc,
        runningDevicesCount: runningDevices,
        openLoungeCount: openLounge,
        psRevenuePiasters: psRev,
        loungeRevenuePiasters: loungeRev,
        creditCollectedPiasters: creditCol,
        expensesPiasters: expenses,
        salariesPiasters: salaries,
        expectedCashPiasters: expectedCash,
        instapayNetPiasters: instapayNet,
        walletNetPiasters: walletNet,
        creditIssuedPiasters: creditIssued,
        rows: detailRows,
      );
    } on Exception catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'تعذر تحميل اليومية: $e',
      );
    }
  }

  /// Closes the current shift (`Z-Report`), posting any non-zero drawer
  /// over/short variance to `5050 ↔ 1010` and advancing the shift start clock.
  Future<({String? error, int variancePiasters})> closeShift({
    required int countedCashPiasters,
    String notes = '',
  }) async {
    final StaffSession? session = _staff;
    if (session == null) {
      return (error: 'لا توجد جلسة نشطة.', variancePiasters: 0);
    }
    final int variance = countedCashPiasters - state.expectedCashPiasters;
    final DateTime nowUtc = DateTime.now().toUtc();
    try {
      await _db.transaction(() async {
        if (variance != 0) {
          final String varianceMemo = variance > 0
              ? 'زيادة جرد درج تقفيل الوردية'
              : 'عجز جرد درج تقفيل الوردية';
          await ref.read(postingServiceProvider).postEntry(
            tenantId: session.tenantId,
            branchId: session.branchId.isEmpty ? null : session.branchId,
            entryKind: 'shift_variance',
            processedByUserId: session.userId,
            memo: notes.trim().isEmpty ? varianceMemo : '$varianceMemo — ${notes.trim()}',
            postedAtUtc: nowUtc,
            lines: <JournalLineDraft>[
              JournalLineDraft(
                accountCode: LedgerAccountCodes.cashDrawer,
                amountPiasters: variance,
                lineMemo: varianceMemo,
              ),
              JournalLineDraft(
                accountCode: LedgerAccountCodes.cashVariance,
                amountPiasters: -variance,
                lineMemo: varianceMemo,
              ),
            ],
          );
        }
        await _db.accountingDao.insertAuditLog(
          AuditLogsCompanion.insert(
            id: _uuid.v4(),
            tenantId: session.tenantId,
            branchId: Value<String?>(session.branchId.isEmpty ? null : session.branchId),
            actorUserId: Value<String?>(session.userId),
            action: 'shift_z_report_closed',
            severity: Value<String>(variance == 0 ? 'info' : 'warning'),
            entityType: 'shift',
            summary: Value<String>(
              'تقفيل الوردية — المتوقع: ${state.expectedCashPiasters} / الفعلي: $countedCashPiasters / الفرق: $variance قرش',
            ),
            createdAt: Value<DateTime>(nowUtc),
          ),
        );
        await _writeShiftStart(nowUtc.add(const Duration(milliseconds: 1)));
      });
      await refresh();
      try {
        await ref.read(expensesProvider.notifier).refresh();
      } on Object {
        // Expenses provider may not be mounted in isolated tests.
      }
      return (error: null, variancePiasters: variance);
    } on Exception catch (e) {
      return (error: 'فشل تقفيل الوردية: $e', variancePiasters: 0);
    }
  }

  Future<void> _writeShiftStart(DateTime dtUtc) {
    return _db.into(_db.cacheMeta).insertOnConflictUpdate(
      CacheMetaCompanion.insert(
        key: _metaShiftStartKey,
        value: dtUtc.toIso8601String(),
        updatedAt: Value<DateTime>(dtUtc),
      ),
    );
  }

  static String _kindLabel(String kind) => switch (kind) {
    'session_sale' => 'مبيعات أجهزة',
    'lounge_sale' => 'مبيعات صالة',
    'credit_sale' => 'بيع آجل',
    'customer_payment' => 'تحصيل مديونية',
    'expense' => 'مصروف تشغيلي',
    'ingredient_purchase' => 'شراء خامات',
    'waste' => 'هالك',
    'stocktake_adjust' => 'تسوية جرد',
    'salary_withdrawal' => 'مسحوبات موظف',
    'salary_settlement' => 'صرف راتب',
    'tournament_fee' => 'رسوم بطولة',
    'tournament_prize' => 'جائزة بطولة',
    'shift_variance' => 'فرق جرد صندوق',
    'opening_balance' => 'رصيد افتتاحي',
    'reversal' => 'قيد عكسي',
    _ => kind,
  };
}

final NotifierProvider<JournalShiftController, ShiftJournalState>
journalShiftProvider =
    NotifierProvider<JournalShiftController, ShiftJournalState>(
      JournalShiftController.new,
    );
