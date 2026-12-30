import 'package:classico_pro/core/accounting/accounting_exception.dart';
import 'package:classico_pro/core/accounting/reversal_service.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:drift/drift.dart';

/// Atomic soft-void & subledger-sync orchestrators ensuring GL,
/// `customer_ledger`, `customers.balance_piasters`, `stock_movements`, and
/// document statuses NEVER split-brain on cancellation (fixes S3-C3 & S3-C4).
class VoucherReversalHelper {
  const VoucherReversalHelper(this.db, this.reversal);

  final AppDatabase db;
  final ReversalService reversal;

  Future<String> voidExpense({
    required String tenantId,
    required String expenseId,
    required String journalEntryId,
    required String processedByUserId,
    required String reason,
    DateTime? nowUtc,
  }) async {
    final DateTime whenUtc = (nowUtc ?? DateTime.now()).toUtc();
    late String reversalEntryId;

    await db.transaction(() async {
      final ExpenseRow? expense = await db.accountingDao.getExpense(
        tenantId,
        expenseId,
      );
      if (expense == null) {
        throw const AccountingException('EXPENSE_NOT_FOUND', 'المصروف غير موجود.');
      }
      if (expense.isVoided) {
        throw const AccountingException(
          'EXPENSE_ALREADY_VOIDED',
          'تم إلغاء هذا المصروف مسبقاً.',
        );
      }
      final JournalEntryRow? origJ = await db.accountingDao.getJournalEntry(
        tenantId,
        journalEntryId,
      );
      if (origJ == null ||
          (origJ.entryKind != 'expense' &&
              origJ.entryKind != 'ingredient_purchase') ||
          (origJ.sourceEntityId != null &&
              origJ.sourceEntityId != expenseId)) {
        throw const AccountingException(
          'JOURNAL_MISMATCH',
          'القيد الممرر لا يطابق سجل المصروف المطلوب إلغاؤه.',
        );
      }

      reversalEntryId = await reversal.reverseJournalEntry(
        tenantId: tenantId,
        originalEntryId: journalEntryId,
        processedByUserId: processedByUserId,
        reason: reason,
        postedAtUtc: whenUtc,
      );

      if (expense.rawIngredientId != null) {
        final ({List<String> reversalMovementIds, int reversedCogsPiasters})
        stockRev = await reversal.reverseSourceStockMovements(
          tenantId: tenantId,
          sourceEntityType: 'expense',
          sourceEntityId: expenseId,
          processedByUserId: processedByUserId,
          reason: reason,
          nowUtc: whenUtc,
        );
        if (stockRev.reversalMovementIds.isEmpty) {
          throw const AccountingException(
            'LINKED_STOCK_MISSING',
            'تعذّر العثور على حركة شراء المخزون المرتبطة بهذا المصروف لمنع عدم التطابق.',
          );
        }
      }

      await db.accountingDao.markExpenseVoided(
        tenantId,
        expenseId,
        reversalEntryId,
      );
    });

    return reversalEntryId;
  }

  Future<String> voidSalaryRecord({
    required String tenantId,
    required String salaryRecordId,
    required String journalEntryId,
    required String processedByUserId,
    required String reason,
    DateTime? nowUtc,
  }) async {
    final DateTime whenUtc = (nowUtc ?? DateTime.now()).toUtc();
    late String reversalEntryId;

    await db.transaction(() async {
      final SalaryRecordRow? record = await db.accountingDao.getSalaryRecord(
        tenantId,
        salaryRecordId,
      );
      if (record == null) {
        throw const AccountingException(
          'SALARY_NOT_FOUND',
          'سجل الراتب غير موجود.',
        );
      }
      if (record.isVoided) {
        throw const AccountingException(
          'SALARY_ALREADY_VOIDED',
          'تم إلغاء سجل الراتب مسبقاً.',
        );
      }
      final JournalEntryRow? origJ = await db.accountingDao.getJournalEntry(
        tenantId,
        journalEntryId,
      );
      if (origJ == null ||
          (origJ.entryKind != 'salary_withdrawal' &&
              origJ.entryKind != 'salary_settlement') ||
          (origJ.sourceEntityId != null &&
              origJ.sourceEntityId != salaryRecordId)) {
        throw const AccountingException(
          'JOURNAL_MISMATCH',
          'القيد الممرر لا يطابق سجل الراتب المطلوب إلغاؤه.',
        );
      }

      reversalEntryId = await reversal.reverseJournalEntry(
        tenantId: tenantId,
        originalEntryId: journalEntryId,
        processedByUserId: processedByUserId,
        reason: reason,
        postedAtUtc: whenUtc,
      );
      await db.accountingDao.markSalaryRecordVoided(tenantId, salaryRecordId);
    });

    return reversalEntryId;
  }

  /// Atomically voids a `customer_payment` across GL + `customer_ledger` +
  /// `customers.balance_piasters` (reopening archived customer automatically!).
  Future<({String reversalJournalId, String reversalLedgerId, int newBalancePiasters})>
  voidCustomerPayment({
    required String tenantId,
    required String paymentJournalId,
    required String paymentLedgerId,
    required String processedByUserId,
    required String reason,
    DateTime? nowUtc,
  }) async {
    final DateTime whenUtc = (nowUtc ?? DateTime.now()).toUtc();
    late String revJId;
    late ({String ledgerId, int newBalancePiasters}) revL;

    await db.transaction(() async {
      final JournalEntryRow? origJ = await db.accountingDao.getJournalEntry(
        tenantId,
        paymentJournalId,
      );
      final CustomerLedgerRow? origL = await db.accountingDao
          .getCustomerLedgerEntry(tenantId, paymentLedgerId);
      if (origJ == null || origJ.entryKind != 'customer_payment') {
        throw const AccountingException(
          'INVALID_PAYMENT_JOURNAL',
          'القيد الممرر ليس قيد سداد عميل.',
        );
      }
      if (origL == null ||
          origL.entryType != 'payment' ||
          origL.sourceEntityId != paymentJournalId) {
        throw const AccountingException(
          'PAYMENT_LEDGER_MISMATCH',
          'سطر دفتر العميل لا يطابق قيد السداد.',
        );
      }

      revJId = await reversal.reverseJournalEntry(
        tenantId: tenantId,
        originalEntryId: paymentJournalId,
        processedByUserId: processedByUserId,
        reason: reason,
        postedAtUtc: whenUtc,
      );
      revL = await reversal.reverseCustomerLedgerEntry(
        tenantId: tenantId,
        originalLedgerId: paymentLedgerId,
        processedByUserId: processedByUserId,
        reason: reason,
        postedAtUtc: whenUtc,
      );
    });

    return (
      reversalJournalId: revJId,
      reversalLedgerId: revL.ledgerId,
      newBalancePiasters: revL.newBalancePiasters,
    );
  }

  /// Atomically voids a closed session (GL + stock + linked customer_ledger).
  Future<String> voidClosedSession({
    required String tenantId,
    required String sessionId,
    required String journalEntryId,
    required String processedByUserId,
    required String reason,
    List<String> linkedCustomerLedgerIds = const <String>[],
    DateTime? nowUtc,
  }) async {
    final DateTime whenUtc = (nowUtc ?? DateTime.now()).toUtc();
    late String revJId;

    await db.transaction(() async {
      final SessionRow? session = await db.operationsDao.getSession(
        tenantId,
        sessionId,
      );
      if (session == null || session.status != 'closed') {
        throw const AccountingException(
          'SESSION_NOT_CLOSED',
          'الجلسة غير مغلقة أو غير موجودة.',
        );
      }
      revJId = await reversal.reverseJournalEntry(
        tenantId: tenantId,
        originalEntryId: journalEntryId,
        processedByUserId: processedByUserId,
        reason: reason,
        postedAtUtc: whenUtc,
      );
      await reversal.reverseSourceStockMovements(
        tenantId: tenantId,
        sourceEntityType: 'session',
        sourceEntityId: sessionId,
        processedByUserId: processedByUserId,
        reason: reason,
        nowUtc: whenUtc,
      );
      for (final String ledgerId in linkedCustomerLedgerIds) {
        await reversal.reverseCustomerLedgerEntry(
          tenantId: tenantId,
          originalLedgerId: ledgerId,
          processedByUserId: processedByUserId,
          reason: reason,
          postedAtUtc: whenUtc,
        );
      }
      await db.operationsDao.updateSession(
        tenantId,
        sessionId,
        SessionsCompanion(
          status: const Value<String>('voided'),
          paymentStatus: const Value<String>('voided'),
          processedByUserId: Value<String?>(processedByUserId),
          version: Value<int>(session.version + 1),
          updatedAt: Value<DateTime>(whenUtc),
        ),
      );
    });

    return revJId;
  }
}
