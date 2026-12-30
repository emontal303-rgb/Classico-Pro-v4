import 'package:classico_pro/core/accounting/accounting_exception.dart';
import 'package:classico_pro/core/accounting/business_clock.dart';
import 'package:classico_pro/core/accounting/daily_summary_updater.dart';
import 'package:classico_pro/core/accounting/ledger_account_codes.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

/// A single signed line to post into `journal_lines`.
/// Positive = Debit (مدين), negative = Credit (دائن).
class JournalLineDraft {
  const JournalLineDraft({
    required this.accountCode,
    required this.amountPiasters,
    this.lineMemo = '',
  });

  final String accountCode;
  final int amountPiasters;
  final String lineMemo;
}

/// Core double-entry posting engine (single financial source of truth).
class PostingService {
  PostingService(this.db, {Uuid? uuid, this.shiftCutoffHour = 0})
    : _uuid = uuid ?? const Uuid();

  final AppDatabase db;
  final Uuid _uuid;
  final int shiftCutoffHour;

  String newId() => _uuid.v4();

  Future<void> ensureDefaultAccounts(String tenantId) async {
    final DateTime nowUtc = DateTime.now().toUtc();
    for (final DefaultAccountDef def in LedgerAccountCodes.defaults) {
      final LedgerAccountRow? existing = await db.accountingDao
          .findAccountByCode(tenantId, def.code);
      if (existing != null) continue;
      await db.accountingDao.insertAccount(
        LedgerAccountsCompanion.insert(
          id: newId(),
          tenantId: tenantId,
          code: def.code,
          name: def.name,
          accountType: def.accountType,
          isSystem: const Value<bool>(true),
          createdAt: Value<DateTime>(nowUtc),
          updatedAt: Value<DateTime>(nowUtc),
        ),
      );
    }
  }

  /// Validates and posts a balanced double-entry journal entry plus updates
  /// `daily_financial_summaries` using `Africa/Cairo` local business date.
  Future<String> postEntry({
    required String tenantId,
    String? branchId,
    required String entryKind,
    required List<JournalLineDraft> lines,
    required String processedByUserId,
    String? sourceEntityType,
    String? sourceEntityId,
    String? reversalOfId,
    String? originalEntryKind,
    String memo = '',
    DateTime? postedAtUtc,
    int sessionsCountDelta = 0,
    int loungeCountDelta = 0,
  }) async {
    if (processedByUserId.trim().isEmpty) {
      throw const AccountingException(
        'MISSING_ACTOR',
        'يجب تحديد الموظف المسؤول عن القيد المحاسبي.',
      );
    }
    if (lines.isEmpty) {
      throw const AccountingException(
        'EMPTY_JOURNAL_ENTRY',
        'لا يمكن ترحيل قيد محاسبي بدون سطور.',
      );
    }
    if (entryKind == 'reversal' && originalEntryKind == null) {
      throw const AccountingException(
        'MISSING_ORIGINAL_ENTRY_KIND',
        'يجب تحديد نوع القيد الأصلي عند ترحيل قيد عكسي.',
      );
    }

    BigInt balanceCheck = BigInt.zero;
    for (final JournalLineDraft line in lines) {
      if (line.amountPiasters == 0) {
        throw AccountingException(
          'ZERO_JOURNAL_LINE',
          'قيمة سطر القيد للحساب ${line.accountCode} لا يمكن أن تكون صفراً.',
        );
      }
      balanceCheck += BigInt.from(line.amountPiasters);
    }
    if (balanceCheck != BigInt.zero) {
      throw AccountingException(
        'UNBALANCED_JOURNAL_ENTRY',
        'القيد المحاسبي غير متوازن (الفرق: $balanceCheck قرش، يجب أن يساوي 0).',
      );
    }

    final DateTime whenUtc = (postedAtUtc ?? DateTime.now()).toUtc();
    final String entryId = newId();

    await db.transaction(() async {
      await _assertTenantActorAndBranch(tenantId, processedByUserId, branchId);
      final List<JournalLinesCompanion> rowLines = <JournalLinesCompanion>[];
      final Map<String, int> deltasByCode = <String, int>{};

      for (final JournalLineDraft line in lines) {
        final LedgerAccountRow? account = await db.accountingDao
            .findAccountByCode(tenantId, line.accountCode);
        if (account == null) {
          throw AccountingException(
            'ACCOUNT_NOT_FOUND',
            'الحساب المحاسبي غير موجود: ${line.accountCode}',
          );
        }
        rowLines.add(
          JournalLinesCompanion.insert(
            id: newId(),
            tenantId: tenantId,
            journalEntryId: entryId,
            accountId: account.id,
            amountPiasters: line.amountPiasters,
            lineMemo: Value<String>(line.lineMemo),
            createdAt: Value<DateTime>(whenUtc),
            updatedAt: Value<DateTime>(whenUtc),
          ),
        );
        deltasByCode[line.accountCode] =
            (deltasByCode[line.accountCode] ?? 0) + line.amountPiasters;
      }

      await db.accountingDao.insertJournalEntry(
        JournalEntriesCompanion.insert(
          id: entryId,
          tenantId: tenantId,
          branchId: Value<String?>(branchId),
          entryKind: entryKind,
          sourceEntityType: Value<String?>(sourceEntityType),
          sourceEntityId: Value<String?>(sourceEntityId),
          reversalOfId: Value<String?>(reversalOfId),
          processedByUserId: Value<String?>(processedByUserId),
          memo: Value<String>(memo),
          postedAt: Value<DateTime>(whenUtc),
          createdAt: Value<DateTime>(whenUtc),
          updatedAt: Value<DateTime>(whenUtc),
        ),
      );
      await db.accountingDao.insertJournalLines(rowLines);

      await applyDailySummaryDelta(
        db: db,
        newId: newId,
        tenantId: tenantId,
        branchId: branchId,
        summaryDate: BusinessClock.businessDateKey(
          whenUtc,
          shiftCutoffHour: shiftCutoffHour,
        ),
        entryKind: entryKind,
        originalEntryKind: originalEntryKind,
        deltasByCode: deltasByCode,
        sessionsCountDelta: sessionsCountDelta,
        loungeCountDelta: loungeCountDelta,
        nowUtc: whenUtc,
      );
    });

    return entryId;
  }

  /// Appends an immutable `customer_ledger` entry with sign-polarity check.
  Future<({String ledgerId, int newBalancePiasters})> appendCustomerLedger({
    required String tenantId,
    String? branchId,
    required String customerId,
    required String entryType,
    required int amountPiasters,
    required String processedByUserId,
    required String description,
    String? sourceEntityType,
    String? sourceEntityId,
    String? reversalOfId,
    DateTime? postedAtUtc,
  }) async {
    if (processedByUserId.trim().isEmpty) {
      throw const AccountingException(
        'MISSING_ACTOR',
        'يجب تحديد الموظف المسؤول عن حركة العميل.',
      );
    }
    if (amountPiasters == 0) {
      throw const AccountingException(
        'ZERO_LEDGER_ENTRY',
        'قيمة حركة العميل لا يمكن أن تكون صفراً.',
      );
    }
    _validateLedgerPolarity(entryType, amountPiasters);

    final DateTime whenUtc = (postedAtUtc ?? DateTime.now()).toUtc();
    final String ledgerId = newId();
    int newBalance = 0;

    await db.transaction(() async {
      await _assertTenantActorAndBranch(tenantId, processedByUserId, branchId);
      final CustomerRow? customer = await db.operationsDao.getCustomer(
        tenantId,
        customerId,
      );
      if (customer == null || customer.deletedAt != null) {
        throw const AccountingException(
          'CUSTOMER_NOT_FOUND',
          'العميل غير موجود أو لا يتبع هذا النشاط.',
        );
      }

      newBalance = customer.balancePiasters + amountPiasters;
      await db.accountingDao.insertCustomerLedger(
        CustomerLedgerCompanion.insert(
          id: ledgerId,
          tenantId: tenantId,
          branchId: Value<String?>(branchId),
          customerId: customerId,
          entryType: entryType,
          amountPiasters: amountPiasters,
          runningBalancePiasters: Value<int>(newBalance),
          sourceEntityType: Value<String?>(sourceEntityType),
          sourceEntityId: Value<String?>(sourceEntityId),
          reversalOfId: Value<String?>(reversalOfId),
          processedByUserId: processedByUserId,
          description: Value<String>(description),
          postedAt: Value<DateTime>(whenUtc),
          createdAt: Value<DateTime>(whenUtc),
          updatedAt: Value<DateTime>(whenUtc),
        ),
      );
      await db.operationsDao.updateCustomer(
        tenantId,
        customerId,
        CustomersCompanion(
          balancePiasters: Value<int>(newBalance),
          // Automatically reopen archived customer if a reversal restores debt!
          isArchived: Value<bool>(
            newBalance != 0 ? false : customer.isArchived,
          ),
          updatedAt: Value<DateTime>(whenUtc),
        ),
      );
    });

    return (ledgerId: ledgerId, newBalancePiasters: newBalance);
  }

  Future<String> writeAuditLog({
    required String tenantId,
    String? branchId,
    String? deviceId,
    required String actorUserId,
    required String action,
    String severity = 'info',
    required String entityType,
    String? entityId,
    String summary = '',
    String? beforeJson,
    String? afterJson,
    DateTime? createdAtUtc,
  }) async {
    if (actorUserId.trim().isEmpty) {
      throw const AccountingException(
        'MISSING_ACTOR',
        'يجب تحديد المستخدم المسؤول عن سجل التدقيق.',
      );
    }
    final String id = newId();
    await db.accountingDao.insertAuditLog(
      AuditLogsCompanion.insert(
        id: id,
        tenantId: tenantId,
        branchId: Value<String?>(branchId),
        deviceId: Value<String?>(deviceId),
        actorUserId: Value<String?>(actorUserId),
        action: action,
        severity: Value<String>(severity),
        entityType: entityType,
        entityId: Value<String?>(entityId),
        summary: Value<String>(summary),
        beforeJson: Value<String?>(beforeJson),
        afterJson: Value<String?>(afterJson),
        createdAt: Value<DateTime>((createdAtUtc ?? DateTime.now()).toUtc()),
      ),
    );
    return id;
  }

  Future<void> _assertTenantActorAndBranch(
    String tenantId,
    String userId,
    String? branchId,
  ) async {
    if (!await db.accountingDao.userExistsInTenant(tenantId, userId)) {
      throw const AccountingException(
        'ACTOR_NOT_FOUND',
        'الموظف المسؤول غير موجود ضمن هذا النشاط.',
      );
    }
    if (branchId != null &&
        !await db.accountingDao.branchExistsInTenant(tenantId, branchId)) {
      throw const AccountingException(
        'BRANCH_NOT_FOUND',
        'الفرع المحدد غير موجود ضمن هذا النشاط.',
      );
    }
  }

  static void _validateLedgerPolarity(String entryType, int amountPiasters) {
    switch (entryType) {
      case 'payment':
        if (amountPiasters >= 0) {
          throw const AccountingException(
            'INVALID_LEDGER_SIGN',
            'مبلغ السداد في دفتر العميل يجب أن يكون سالباً.',
          );
        }
      case 'debt_session':
      case 'debt_lounge':
      case 'debt_order':
      case 'opening_balance':
        if (amountPiasters <= 0) {
          throw const AccountingException(
            'INVALID_LEDGER_SIGN',
            'قيمة المديونية في دفتر العميل يجب أن تكون موجبة.',
          );
        }
    }
  }

  static String isoDateUtc(DateTime dt) => BusinessClock.businessDateKey(dt);
}
