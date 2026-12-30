import 'package:classico_pro/core/accounting/accounting_exception.dart';
import 'package:classico_pro/core/accounting/posting_service.dart';
import 'package:classico_pro/core/accounting/scaled_qty.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:drift/drift.dart';

/// Immutable reversal engine: never mutates or deletes posted ledger rows,
/// stock movements, or customer ledger lines. Restores WAC accurately on
/// purchase reversals and rejects cross-tenant mismatches.
class ReversalService {
  ReversalService(this.db, this.posting);

  final AppDatabase db;
  final PostingService posting;

  /// Reverses a posted [originalEntryId] with exact negated journal lines,
  /// preserving `original_posted_at` inside memo/audit metadata while booking
  /// the reversal on [postedAtUtc] (standard accrual auditability).
  Future<String> reverseJournalEntry({
    required String tenantId,
    required String originalEntryId,
    required String processedByUserId,
    required String reason,
    DateTime? postedAtUtc,
    int? sessionsCountDeltaOverride,
    int? loungeCountDeltaOverride,
  }) async {
    if (processedByUserId.trim().isEmpty) {
      throw const AccountingException(
        'MISSING_ACTOR',
        'يجب تحديد الموظف المسؤول عن القيد العكسي.',
      );
    }
    final DateTime whenUtc = (postedAtUtc ?? DateTime.now()).toUtc();
    late String reversalEntryId;

    await db.transaction(() async {
      final JournalEntryRow? orig = await db.accountingDao.getJournalEntry(
        tenantId,
        originalEntryId,
      );
      if (orig == null) {
        throw const AccountingException(
          'JOURNAL_NOT_FOUND',
          'القيد المحاسبي المطلوب عكسه غير موجود.',
        );
      }
      if (orig.entryKind == 'reversal') {
        throw const AccountingException(
          'CANNOT_REVERSE_REVERSAL',
          'لا يمكن عكس قيد عكسي.',
        );
      }
      final JournalEntryRow? existingReversal = await db.accountingDao
          .findReversalOfJournalEntry(tenantId, originalEntryId);
      if (existingReversal != null) {
        throw const AccountingException(
          'ALREADY_REVERSED',
          'تم عكس هذا القيد المحاسبي مسبقاً.',
        );
      }

      final List<JournalLineRow> origLines = await db.accountingDao
          .getJournalLines(tenantId, originalEntryId);
      if (origLines.isEmpty) {
        throw const AccountingException(
          'EMPTY_JOURNAL_ENTRY',
          'القيد الأصلي لا يحتوي على سطور.',
        );
      }

      final List<LedgerAccountRow> accounts = await db.accountingDao
          .listAccounts(tenantId);
      final Map<String, String> codeById = <String, String>{
        for (final LedgerAccountRow a in accounts) a.id: a.code,
      };

      final List<JournalLineDraft> negatedLines = origLines
          .map((JournalLineRow l) {
            final String? code = codeById[l.accountId];
            if (code == null) {
              throw AccountingException(
                'ACCOUNT_NOT_FOUND',
                'الحساب غير موجود: ${l.accountId}',
              );
            }
            return JournalLineDraft(
              accountCode: code,
              amountPiasters: -l.amountPiasters,
              lineMemo: 'عكس: ${l.lineMemo}',
            );
          })
          .toList(growable: false);

      final int sessionsDelta = sessionsCountDeltaOverride ??
          (orig.entryKind == 'session_sale' ||
                  (orig.entryKind == 'credit_sale' &&
                      orig.sourceEntityType == 'session')
              ? -1
              : 0);
      final int loungeDelta = loungeCountDeltaOverride ??
          (orig.entryKind == 'lounge_sale' ||
                  (orig.entryKind == 'credit_sale' &&
                      orig.sourceEntityType == 'lounge_invoice')
              ? -1
              : 0);
      final String origDate = orig.postedAt.toUtc().toIso8601String();

      reversalEntryId = await posting.postEntry(
        tenantId: tenantId,
        branchId: orig.branchId,
        entryKind: 'reversal',
        originalEntryKind: orig.entryKind,
        lines: negatedLines,
        processedByUserId: processedByUserId,
        sourceEntityType: orig.sourceEntityType,
        sourceEntityId: orig.sourceEntityId,
        reversalOfId: orig.id,
        memo: 'قيد عكسي (أصل: $origDate): $reason',
        postedAtUtc: whenUtc,
        sessionsCountDelta: sessionsDelta,
        loungeCountDelta: loungeDelta,
      );

      await posting.writeAuditLog(
        tenantId: tenantId,
        branchId: orig.branchId,
        actorUserId: processedByUserId,
        action: 'journal_reversed',
        severity: 'warning',
        entityType: 'journal_entry',
        entityId: reversalEntryId,
        summary: 'عكس القيد $originalEntryId (تاريخ الأصل: $origDate) — $reason',
        createdAtUtc: whenUtc,
      );
    });

    return reversalEntryId;
  }

  /// Reverses a single immutable `customer_ledger` entry without deleting it.
  Future<({String ledgerId, int newBalancePiasters})>
  reverseCustomerLedgerEntry({
    required String tenantId,
    required String originalLedgerId,
    required String processedByUserId,
    required String reason,
    DateTime? postedAtUtc,
  }) async {
    final DateTime whenUtc = (postedAtUtc ?? DateTime.now()).toUtc();
    late ({String ledgerId, int newBalancePiasters}) result;

    await db.transaction(() async {
      final CustomerLedgerRow? orig = await db.accountingDao
          .getCustomerLedgerEntry(tenantId, originalLedgerId);
      if (orig == null) {
        throw const AccountingException(
          'LEDGER_NOT_FOUND',
          'حركة العميل المطلوبة غير موجودة.',
        );
      }
      if (orig.entryType == 'reversal') {
        throw const AccountingException(
          'CANNOT_REVERSE_REVERSAL',
          'لا يمكن عكس حركة عكسية.',
        );
      }
      final CustomerLedgerRow? existingRev = await db.accountingDao
          .findReversalOfCustomerLedger(tenantId, originalLedgerId);
      if (existingRev != null) {
        throw const AccountingException(
          'ALREADY_REVERSED',
          'تم عكس حركة العميل هذه مسبقاً.',
        );
      }

      result = await posting.appendCustomerLedger(
        tenantId: tenantId,
        branchId: orig.branchId,
        customerId: orig.customerId,
        entryType: 'reversal',
        amountPiasters: -orig.amountPiasters,
        processedByUserId: processedByUserId,
        description: 'إلغاء حركة سابقة: $reason',
        sourceEntityType: orig.sourceEntityType,
        sourceEntityId: orig.sourceEntityId,
        reversalOfId: orig.id,
        postedAtUtc: whenUtc,
      );

      await posting.writeAuditLog(
        tenantId: tenantId,
        branchId: orig.branchId,
        actorUserId: processedByUserId,
        action: 'customer_ledger_reversed',
        severity: 'warning',
        entityType: 'customer_ledger',
        entityId: result.ledgerId,
        summary: 'عكس حركة عميل $originalLedgerId — $reason',
        createdAtUtc: whenUtc,
      );
    });

    return result;
  }

  /// Reverses all stock movements for `(sourceEntityType, sourceEntityId)`,
  /// restoring WAC accurately whenever a `purchase` movement is reversed!
  Future<({List<String> reversalMovementIds, int reversedCogsPiasters})>
  reverseSourceStockMovements({
    required String tenantId,
    required String sourceEntityType,
    required String sourceEntityId,
    required String processedByUserId,
    required String reason,
    DateTime? nowUtc,
  }) async {
    if (processedByUserId.trim().isEmpty) {
      throw const AccountingException(
        'MISSING_ACTOR',
        'يجب تحديد الموظف المسؤول عن عكس المخزون.',
      );
    }
    final DateTime whenUtc = (nowUtc ?? DateTime.now()).toUtc();
    final String revSourceType = '${sourceEntityType}_reversal';
    final List<String> createdIds = <String>[];
    int reversedCogs = 0;

    await db.transaction(() async {
      final List<StockMovementRow> alreadyRev = await db.inventoryDao
          .listMovementsForSource(
            tenantId: tenantId,
            sourceEntityType: revSourceType,
            sourceEntityId: sourceEntityId,
          );
      if (alreadyRev.isNotEmpty) {
        throw const AccountingException(
          'STOCK_ALREADY_REVERSED',
          'تم عكس حركات المخزون لهذه الفاتورة مسبقاً.',
        );
      }

      final List<StockMovementRow> originals = await db.inventoryDao
          .listMovementsForSource(
            tenantId: tenantId,
            sourceEntityType: sourceEntityType,
            sourceEntityId: sourceEntityId,
          );

      for (final StockMovementRow mov in originals) {
        if (mov.movementType == 'void_reversal') continue;
        final RawIngredientRow? ing = await db.inventoryDao.getIngredient(
          tenantId,
          mov.rawIngredientId,
        );
        if (ing == null) continue;

        final int reverseDelta = -mov.qtyDelta;
        final int reverseCost = -mov.totalCostPiasters;
        final int nextQty = ing.currentQty + reverseDelta;
        final int nextWac = mov.movementType == 'purchase'
            ? ScaledQty.reverseWeightedAverageCostScaled(
                currentQtyScaled: ing.currentQty,
                currentWacScaled: ing.wacCostPiastersPerUnit,
                reversedPurchaseQtyScaled: mov.qtyDelta,
                reversedPurchaseTotalCostPiasters: mov.totalCostPiasters,
              )
            : ing.wacCostPiastersPerUnit;

        final String revId = posting.newId();
        await db.inventoryDao.insertStockMovement(
          StockMovementsCompanion.insert(
            id: revId,
            tenantId: tenantId,
            branchId: Value<String?>(mov.branchId),
            rawIngredientId: mov.rawIngredientId,
            movementType: 'void_reversal',
            qtyDelta: reverseDelta,
            unitCostPiasters: Value<int>(mov.unitCostPiasters),
            totalCostPiasters: Value<int>(reverseCost),
            sourceEntityType: Value<String?>(revSourceType),
            sourceEntityId: Value<String?>(sourceEntityId),
            processedByUserId: Value<String?>(processedByUserId),
            notes: Value<String>('عكس حركة ${mov.id} — $reason'),
            createdAt: Value<DateTime>(whenUtc),
            updatedAt: Value<DateTime>(whenUtc),
          ),
        );
        await db.inventoryDao.updateIngredientStockAndWac(
          tenantId: tenantId,
          id: ing.id,
          currentQtyScaled: nextQty,
          wacCostScaled: nextWac,
        );
        createdIds.add(revId);
        if (mov.movementType == 'sale_deduction') {
          reversedCogs += mov.totalCostPiasters;
        }
      }

      if (createdIds.isNotEmpty) {
        await posting.writeAuditLog(
          tenantId: tenantId,
          actorUserId: processedByUserId,
          action: 'stock_movements_reversed',
          severity: 'warning',
          entityType: sourceEntityType,
          entityId: sourceEntityId,
          summary: 'عكس ${createdIds.length} حركة مخزون — $reason',
          createdAtUtc: whenUtc,
        );
      }
    });

    return (
      reversalMovementIds: createdIds,
      reversedCogsPiasters: reversedCogs,
    );
  }
}
