import 'dart:async';

import 'package:classico_pro/core/accounting/accounting_exception.dart';
import 'package:classico_pro/core/accounting/business_clock.dart';
import 'package:classico_pro/core/accounting/ledger_account_codes.dart';
import 'package:classico_pro/core/accounting/posting_service.dart';
import 'package:classico_pro/core/accounting/scaled_qty.dart';
import 'package:classico_pro/core/catalog/expense_category_catalog.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/operations/operations_providers.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/settings/reports_controller.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

class ExpensesState {
  const ExpensesState({
    this.isLoading = false,
    this.expenses = const <ExpenseRow>[],
    this.ingredients = const <RawIngredientRow>[],
    this.staffNames = const <String, String>{},
    this.errorMessage,
  });

  final bool isLoading;
  final List<ExpenseRow> expenses;
  final List<RawIngredientRow> ingredients;
  final Map<String, String> staffNames;
  final String? errorMessage;

  int totalActivePiasters(Iterable<ExpenseRow> subset) {
    int sum = 0;
    for (final ExpenseRow e in subset) {
      if (!e.isVoided) sum += e.amountPiasters;
    }
    return sum;
  }

  ExpensesState copyWith({
    bool? isLoading,
    List<ExpenseRow>? expenses,
    List<RawIngredientRow>? ingredients,
    Map<String, String>? staffNames,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ExpensesState(
      isLoading: isLoading ?? this.isLoading,
      expenses: expenses ?? this.expenses,
      ingredients: ingredients ?? this.ingredients,
      staffNames: staffNames ?? this.staffNames,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Shared operating expenses controller with 9 categories, optional atomic
/// `goods` -> raw ingredient purchase link, quick waste, and admin-only
/// reversal voids (NEVER hard-deletes ledger rows!).
class ExpensesController extends Notifier<ExpensesState> {
  static const Uuid _uuid = Uuid();

  @override
  ExpensesState build() => const ExpensesState();

  AppDatabase get _db => ref.read(appDatabaseProvider);
  StaffSession? get _staff => ref.read(activeStaffSessionProvider);

  Future<void> refresh() async {
    final StaffSession? staff = _staff;
    if (staff == null) return;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final CacheMetaRow? meta = await (_db.select(_db.cacheMeta)
            ..where(($CacheMetaTable t) => t.key.equals('current_shift_started_utc')))
          .getSingleOrNull();
      final DateTime wallNow = BusinessClock.toCairoWallTime(DateTime.now().toUtc());
      final DateTime todayStartUtc = DateTime(
        wallNow.year,
        wallNow.month,
        wallNow.day,
      ).toUtc();
      final DateTime shiftStartUtc =
          DateTime.tryParse(meta?.value ?? '')?.toUtc() ?? todayStartUtc;
      final List<ExpenseRow> list =
          await (_db.select(_db.expenses)
                ..where(
                  ($ExpensesTable t) =>
                      t.tenantId.equals(staff.tenantId) &
                      t.deletedAt.isNull() &
                      t.occurredAt.isBiggerOrEqualValue(shiftStartUtc),
                )
                ..orderBy(<OrderingTerm Function($ExpensesTable)>[
                  ($ExpensesTable t) => OrderingTerm.desc(t.occurredAt),
                  ($ExpensesTable t) => OrderingTerm.desc(t.id),
                ])
                ..limit(200))
              .get();
      final List<RawIngredientRow> ings =
          await (_db.select(_db.rawIngredients)
                ..where(
                  ($RawIngredientsTable t) =>
                      t.tenantId.equals(staff.tenantId) &
                      t.deletedAt.isNull() &
                      t.isActive.equals(true),
                )
                ..orderBy(<OrderingTerm Function($RawIngredientsTable)>[
                  ($RawIngredientsTable t) => OrderingTerm.asc(t.name),
                ]))
              .get();
      final Map<String, String> staffNames = await loadStaffNameMap(
        _db,
        staff.tenantId,
      );
      if (!ref.mounted) return;
      state = ExpensesState(
        isLoading: false,
        expenses: list,
        ingredients: ings,
        staffNames: staffNames,
      );
    } on Exception catch (e) {
      if (ref.mounted) {
        state = state.copyWith(isLoading: false, errorMessage: '$e');
      }
    }
  }

  /// Inserts an expense atomically with its double-entry journal posting.
  /// When `category == 'goods'` and [rawIngredientId] is supplied, purchases
  /// into inventory with WAC update and `sourceEntityType: 'expense'`.
  Future<void> addExpense({
    required String category,
    required int amountPiasters,
    String notes = '',
    String paymentMethod = 'cash',
    String? rawIngredientId,
    ScaledQty? inputQty,
    String? inputUnit,
    int? packSize,
  }) async {
    final StaffSession staff = _staff!;
    if (amountPiasters <= 0) {
      throw const AccountingException(
        'INVALID_AMOUNT',
        'قيمة المصروف يجب أن تكون أكبر من صفر.',
      );
    }
    final DateTime nowUtc = DateTime.now().toUtc();
    final String expenseId = _uuid.v4();
    final ExpenseCategoryDef catDef = ExpenseCategoryCatalog.byKey(category);
    final String storageCat = catDef.storageCategory;
    final String taggedNotes = catDef.applyNoteTag(notes);
    final bool linkedPurchase =
        storageCat == 'goods' &&
        rawIngredientId != null &&
        rawIngredientId.isNotEmpty &&
        inputQty != null &&
        inputUnit != null;
    final String? branchId = staff.branchId.isEmpty ? null : staff.branchId;

    await _db.transaction(() async {
      int? purchaseQtyBase;
      if (linkedPurchase) {
        final RawIngredientRow? ing = await _db.inventoryDao.getIngredient(
          staff.tenantId,
          rawIngredientId,
        );
        if (ing == null || ing.deletedAt != null) {
          throw const AccountingException('INGREDIENT_NOT_FOUND', 'الخامة غير موجودة.');
        }
        purchaseQtyBase = UnitConverter.toBaseQtyScaled(
          inputQty: inputQty,
          inputUnit: inputUnit,
          baseUnit: ing.baseUnit,
          packSize: packSize,
        );
        await _db.accountingDao.insertExpense(
          ExpensesCompanion.insert(
            id: expenseId,
            tenantId: staff.tenantId,
            branchId: Value<String?>(branchId),
            category: storageCat,
            amountPiasters: amountPiasters,
            rawIngredientId: Value<String?>(rawIngredientId),
            purchaseQtyBase: Value<int?>(purchaseQtyBase),
            processedByUserId: staff.userId,
            notes: Value<String>(taggedNotes),
            occurredAt: Value<DateTime>(nowUtc),
            createdAt: Value<DateTime>(nowUtc),
            updatedAt: Value<DateTime>(nowUtc),
          ),
        );
        await ref.read(inventoryBomServiceProvider).purchaseIngredient(
          tenantId: staff.tenantId,
          branchId: branchId,
          rawIngredientId: rawIngredientId,
          inputQty: inputQty,
          inputUnit: inputUnit,
          totalCostPiasters: amountPiasters,
          processedByUserId: staff.userId,
          paymentMethod: paymentMethod,
          postJournalEntry: true,
          sourceEntityType: 'expense',
          sourceEntityId: expenseId,
          packSize: packSize,
          notes: taggedNotes,
          occurredAtUtc: nowUtc,
        );
      } else {
        await _db.accountingDao.insertExpense(
          ExpensesCompanion.insert(
            id: expenseId,
            tenantId: staff.tenantId,
            branchId: Value<String?>(branchId),
            category: storageCat,
            amountPiasters: amountPiasters,
            processedByUserId: staff.userId,
            notes: Value<String>(taggedNotes),
            occurredAt: Value<DateTime>(nowUtc),
            createdAt: Value<DateTime>(nowUtc),
            updatedAt: Value<DateTime>(nowUtc),
          ),
        );
        await ref.read(postingServiceProvider).postEntry(
          tenantId: staff.tenantId,
          branchId: branchId,
          entryKind: 'expense',
          sourceEntityType: 'expense',
          sourceEntityId: expenseId,
          processedByUserId: staff.userId,
          memo: taggedNotes.isEmpty ? 'مصروف تشغيلي: ${catDef.label}' : taggedNotes,
          postedAtUtc: nowUtc,
          lines: <JournalLineDraft>[
            JournalLineDraft(
              accountCode: LedgerAccountCodes.operatingExpenses,
              amountPiasters: amountPiasters,
            ),
            JournalLineDraft(
              accountCode: LedgerAccountCodes.assetAccountForPaymentMethod(
                paymentMethod,
              ),
              amountPiasters: -amountPiasters,
            ),
          ],
        );
      }
      await ref.read(postingServiceProvider).writeAuditLog(
        tenantId: staff.tenantId,
        branchId: branchId,
        actorUserId: staff.userId,
        action: 'expense_recorded',
        entityType: 'expense',
        entityId: expenseId,
        summary: 'تسجيل مصروف (${catDef.label}): $amountPiasters قرش',
        createdAtUtc: nowUtc,
      );
    });
    await refresh();
    unawaited(ref.read(reportsProvider.notifier).refreshIfLoaded());
  }

  Future<void> recordQuickWaste({
    required String rawIngredientId,
    required ScaledQty inputQty,
    required String inputUnit,
    String notes = '',
  }) async {
    final StaffSession staff = _staff!;
    await ref.read(inventoryBomServiceProvider).recordWaste(
      tenantId: staff.tenantId,
      branchId: staff.branchId.isEmpty ? null : staff.branchId,
      rawIngredientId: rawIngredientId,
      inputQty: inputQty,
      inputUnit: inputUnit,
      processedByUserId: staff.userId,
      notes: notes,
    );
    await refresh();
    unawaited(ref.read(reportsProvider.notifier).refreshIfLoaded());
  }

  /// Admin-only append-only reversal (never deletes expense or stock history).
  Future<void> voidExpense({
    required String expenseId,
    required String reason,
  }) async {
    final StaffSession staff = _staff!;
    if (!staff.isAdmin) {
      throw const AccountingException(
        'FORBIDDEN',
        'إلغاء المصروفات متاح للمدير فقط.',
      );
    }
    final JournalEntryRow? journal = await (_db.select(_db.journalEntries)
          ..where(
            ($JournalEntriesTable t) =>
                t.tenantId.equals(staff.tenantId) &
                t.sourceEntityType.equals('expense') &
                t.sourceEntityId.equals(expenseId) &
                t.entryKind.isIn(const <String>[
                  'expense',
                  'ingredient_purchase',
                ]),
          )
          ..limit(1))
        .getSingleOrNull();
    if (journal == null) {
      throw const AccountingException(
        'JOURNAL_NOT_FOUND',
        'تعذر العثور على القيد المحاسبي المرتبط بهذا المصروف.',
      );
    }
    await ref.read(voucherReversalHelperProvider).voidExpense(
      tenantId: staff.tenantId,
      expenseId: expenseId,
      journalEntryId: journal.id,
      processedByUserId: staff.userId,
      reason: reason.trim().isEmpty ? 'إلغاء مصروف بقيد عكسي' : reason.trim(),
    );
    await refresh();
    unawaited(ref.read(reportsProvider.notifier).refreshIfLoaded());
  }
}

final NotifierProvider<ExpensesController, ExpensesState> expensesProvider =
    NotifierProvider<ExpensesController, ExpensesState>(ExpensesController.new);
