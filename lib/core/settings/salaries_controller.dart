import 'package:classico_pro/core/accounting/ledger_account_codes.dart';
import 'package:classico_pro/core/accounting/posting_service.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/operations/operations_providers.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

class EmployeeSalarySummaryVm {
  const EmployeeSalarySummaryVm({
    required this.userId,
    required this.name,
    required this.role,
    required this.cycle,
    required this.baseSalaryPiasters,
    required this.unsettledWithdrawalsPiasters,
    required this.remainingPiasters,
    required this.unsettledRecords,
  });

  final String userId;
  final String name;
  final String role;
  final String cycle;
  final int baseSalaryPiasters;
  final int unsettledWithdrawalsPiasters;
  final int remainingPiasters;
  final List<SalaryRecordRow> unsettledRecords;
}

class SalariesState {
  const SalariesState({
    this.isLoading = false,
    this.employees = const <EmployeeSalarySummaryVm>[],
    this.selectedEmployeeId,
    this.errorMessage,
  });

  final bool isLoading;
  final List<EmployeeSalarySummaryVm> employees;
  final String? selectedEmployeeId;
  final String? errorMessage;

  EmployeeSalarySummaryVm? get selectedEmployee {
    if (selectedEmployeeId == null) return null;
    for (final EmployeeSalarySummaryVm e in employees) {
      if (e.userId == selectedEmployeeId) return e;
    }
    return null;
  }

  int get totalBasePiasters =>
      employees.fold<int>(0, (int s, EmployeeSalarySummaryVm e) => s + e.baseSalaryPiasters);
  int get totalWithdrawalsPiasters => employees.fold<int>(
    0,
    (int s, EmployeeSalarySummaryVm e) => s + e.unsettledWithdrawalsPiasters,
  );
  int get totalRemainingPiasters =>
      employees.fold<int>(0, (int s, EmployeeSalarySummaryVm e) => s + e.remainingPiasters);

  SalariesState copyWith({
    bool? isLoading,
    List<EmployeeSalarySummaryVm>? employees,
    String? selectedEmployeeId,
    bool clearSelected = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return SalariesState(
      isLoading: isLoading ?? this.isLoading,
      employees: employees ?? this.employees,
      selectedEmployeeId: clearSelected
          ? null
          : (selectedEmployeeId ?? this.selectedEmployeeId),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class SalariesController extends Notifier<SalariesState> {
  static const Uuid _uuid = Uuid();

  @override
  SalariesState build() => const SalariesState();

  AppDatabase get _db => ref.read(appDatabaseProvider);
  StaffSession? get _staff => ref.read(activeStaffSessionProvider);

  void selectEmployee(String? userId) {
    state = state.copyWith(
      selectedEmployeeId: userId,
      clearSelected: userId == null,
      clearError: true,
    );
  }

  Future<void> refresh() async {
    final StaffSession? session = _staff;
    if (session == null) return;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final List<UserRow> users =
          await (_db.select(_db.users)
                ..where(
                  ($UsersTable t) =>
                      t.tenantId.equals(session.tenantId) &
                      t.deletedAt.isNull() &
                      t.isActive.equals(true),
                )
                ..orderBy(<OrderingTerm Function($UsersTable)>[
                  ($UsersTable t) => OrderingTerm.asc(t.displayName),
                ]))
              .get();

      final List<SalaryRecordRow> records =
          await (_db.select(_db.salaryRecords)
                ..where(
                  ($SalaryRecordsTable t) =>
                      t.tenantId.equals(session.tenantId) &
                      t.deletedAt.isNull() &
                      t.isVoided.equals(false) &
                      t.isSettled.equals(false),
                )
                ..orderBy(<OrderingTerm Function($SalaryRecordsTable)>[
                  ($SalaryRecordsTable t) => OrderingTerm.desc(t.occurredAt),
                ]))
              .get();

      final Map<String, List<SalaryRecordRow>> byEmp =
          <String, List<SalaryRecordRow>>{};
      for (final SalaryRecordRow r in records) {
        byEmp.putIfAbsent(r.employeeUserId, () => <SalaryRecordRow>[]).add(r);
      }

      if (!ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        employees: users.map((UserRow u) {
          final List<SalaryRecordRow> list = byEmp[u.id] ?? const <SalaryRecordRow>[];
          final int withdrawn = list
              .where((SalaryRecordRow r) => r.recordType == 'withdrawal')
              .fold<int>(0, (int s, SalaryRecordRow r) => s + r.amountPiasters);
          return EmployeeSalarySummaryVm(
            userId: u.id,
            name: u.displayName.trim().isNotEmpty ? u.displayName.trim() : u.username,
            role: u.role,
            cycle: u.salaryCycle,
            baseSalaryPiasters: u.baseSalaryPiasters,
            unsettledWithdrawalsPiasters: withdrawn,
            remainingPiasters: u.baseSalaryPiasters - withdrawn,
            unsettledRecords: list,
          );
        }).toList(growable: false),
      );
    } on Exception catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'تعذر تحميل كشوف المرتبات: $e',
      );
    }
  }

  Future<String?> recordWithdrawal({
    required String employeeUserId,
    required int amountPiasters,
    String notes = '',
  }) async {
    final StaffSession? session = _staff;
    if (session == null) return 'لا توجد جلسة نشطة.';
    if (amountPiasters <= 0) return 'المبلغ يجب أن يكون أكبر من صفر.';
    try {
      final DateTime nowUtc = DateTime.now().toUtc();
      final String id = _uuid.v4();
      final PostingService posting = ref.read(postingServiceProvider);
      await _db.transaction(() async {
        await _db.accountingDao.insertSalaryRecord(
          SalaryRecordsCompanion.insert(
            id: id,
            tenantId: session.tenantId,
            branchId: Value<String?>(session.branchId.isEmpty ? null : session.branchId),
            employeeUserId: employeeUserId,
            processedByUserId: session.userId,
            recordType: 'withdrawal',
            amountPiasters: amountPiasters,
            notes: Value<String>(notes.trim()),
            occurredAt: Value<DateTime>(nowUtc),
            createdAt: Value<DateTime>(nowUtc),
            updatedAt: Value<DateTime>(nowUtc),
          ),
        );
        await posting.postEntry(
          tenantId: session.tenantId,
          branchId: session.branchId.isEmpty ? null : session.branchId,
          entryKind: 'salary_withdrawal',
          processedByUserId: session.userId,
          sourceEntityType: 'salary_record',
          sourceEntityId: id,
          memo: notes.trim().isEmpty ? 'مسحوبات موظف' : notes.trim(),
          postedAtUtc: nowUtc,
          lines: <JournalLineDraft>[
            JournalLineDraft(
              accountCode: LedgerAccountCodes.salaries,
              amountPiasters: amountPiasters,
              lineMemo: 'مسحوبات موظف',
            ),
            JournalLineDraft(
              accountCode: LedgerAccountCodes.cashDrawer,
              amountPiasters: -amountPiasters,
              lineMemo: 'صرف من الدرج',
            ),
          ],
        );
      });
      await refresh();
      return null;
    } on Exception catch (e) {
      return 'فشل تسجيل المسحوبات: $e';
    }
  }

  Future<String?> settleRemainingSalary({
    required EmployeeSalarySummaryVm employee,
    String notes = '',
  }) async {
    final StaffSession? session = _staff;
    if (session == null) return 'لا توجد جلسة نشطة.';
    final int payout = employee.remainingPiasters;
    if (payout < 0) {
      return 'المسحوبات تتجاوز الراتب الأساسي، يرجى مراجعة الكشف أولاً.';
    }
    try {
      final DateTime nowUtc = DateTime.now().toUtc();
      final String id = _uuid.v4();
      final PostingService posting = ref.read(postingServiceProvider);
      await _db.transaction(() async {
        for (final SalaryRecordRow old in employee.unsettledRecords) {
          await (_db.update(_db.salaryRecords)
                ..where(($SalaryRecordsTable t) => t.id.equals(old.id)))
              .write(
            SalaryRecordsCompanion(
              isSettled: const Value<bool>(true),
              updatedAt: Value<DateTime>(nowUtc),
            ),
          );
        }
        if (payout > 0) {
          await _db.accountingDao.insertSalaryRecord(
            SalaryRecordsCompanion.insert(
              id: id,
              tenantId: session.tenantId,
              branchId: Value<String?>(session.branchId.isEmpty ? null : session.branchId),
              employeeUserId: employee.userId,
              processedByUserId: session.userId,
              recordType: 'settlement',
              amountPiasters: payout,
              isSettled: const Value<bool>(true),
              notes: Value<String>(
                notes.trim().isEmpty ? 'صرف وتصفية الراتب' : notes.trim(),
              ),
              occurredAt: Value<DateTime>(nowUtc),
              createdAt: Value<DateTime>(nowUtc),
              updatedAt: Value<DateTime>(nowUtc),
            ),
          );
          await posting.postEntry(
            tenantId: session.tenantId,
            branchId: session.branchId.isEmpty ? null : session.branchId,
            entryKind: 'salary_settlement',
            processedByUserId: session.userId,
            sourceEntityType: 'salary_record',
            sourceEntityId: id,
            memo: 'تصفية راتب: ${employee.name}',
            postedAtUtc: nowUtc,
            lines: <JournalLineDraft>[
              JournalLineDraft(
                accountCode: LedgerAccountCodes.salaries,
                amountPiasters: payout,
                lineMemo: 'صرف راتب متبقي',
              ),
              JournalLineDraft(
                accountCode: LedgerAccountCodes.cashDrawer,
                amountPiasters: -payout,
                lineMemo: 'صرف من الدرج',
              ),
            ],
          );
        }
      });
      await refresh();
      return null;
    } on Exception catch (e) {
      return 'فشل تصفية الراتب: $e';
    }
  }

  Future<String?> voidRecord(SalaryRecordRow record, String reason) async {
    final StaffSession? session = _staff;
    if (session == null || !session.isAdmin) {
      return 'إلغاء حركات المرتبات متاح للمدير فقط.';
    }
    final JournalEntryRow? origJ =
        await (_db.select(_db.journalEntries)
              ..where(
                ($JournalEntriesTable t) =>
                    t.tenantId.equals(session.tenantId) &
                    t.sourceEntityId.equals(record.id) &
                    t.entryKind.isNotIn(const <String>['reversal']),
              )
              ..limit(1))
            .getSingleOrNull();
    if (origJ == null) return 'لم يُعثر على القيد المحاسبي المرتبط.';
    try {
      await ref.read(voucherReversalHelperProvider).voidSalaryRecord(
        tenantId: session.tenantId,
        salaryRecordId: record.id,
        journalEntryId: origJ.id,
        processedByUserId: session.userId,
        reason: reason.trim().isEmpty ? 'إلغاء حركة مرتب' : reason.trim(),
      );
      await refresh();
      return null;
    } on Exception catch (e) {
      return e.toString();
    }
  }
}

final NotifierProvider<SalariesController, SalariesState> salariesProvider =
    NotifierProvider<SalariesController, SalariesState>(SalariesController.new);
