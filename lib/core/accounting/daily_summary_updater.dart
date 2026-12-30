import 'package:classico_pro/core/accounting/ledger_account_codes.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:drift/drift.dart';

/// Atomically updates pre-aggregated `daily_financial_summaries` rows inside
/// the caller's journal-posting transaction.
///
/// Includes `5050` (`cashVariance`) in `net_profit_piasters` (fixes S3-H6).
Future<void> applyDailySummaryDelta({
  required AppDatabase db,
  required String Function() newId,
  required String tenantId,
  required String? branchId,
  required String summaryDate,
  required String entryKind,
  required String? originalEntryKind,
  required Map<String, int> deltasByCode,
  required int sessionsCountDelta,
  required int loungeCountDelta,
  required DateTime nowUtc,
}) async {
  // Revenues are credit-normal (negative in journal_lines), so negate.
  final int dPs = -(deltasByCode[LedgerAccountCodes.psRevenue] ?? 0);
  final int dLounge = -(deltasByCode[LedgerAccountCodes.cafeRevenue] ?? 0);
  final int dTourn = -(deltasByCode[LedgerAccountCodes.tournamentRevenue] ?? 0);
  // Expenses/COGS/variance are debit-normal (positive in journal_lines).
  final int dCogs = deltasByCode[LedgerAccountCodes.cogs] ?? 0;
  final int dWaste = deltasByCode[LedgerAccountCodes.waste] ?? 0;
  final int dExpenses = deltasByCode[LedgerAccountCodes.operatingExpenses] ?? 0;
  final int dSalaries = deltasByCode[LedgerAccountCodes.salaries] ?? 0;
  final int dCashVariance = deltasByCode[LedgerAccountCodes.cashVariance] ?? 0;

  final bool isPaymentOrReversalOfPayment =
      entryKind == 'customer_payment' ||
      (entryKind == 'reversal' && originalEntryKind == 'customer_payment');
  final int dCollected = isPaymentOrReversalOfPayment
      ? -(deltasByCode[LedgerAccountCodes.customerReceivables] ?? 0)
      : 0;

  final DailyFinancialSummaryRow? existing = await db.accountingDao
      .getDailySummary(
        tenantId: tenantId,
        branchId: branchId,
        summaryDate: summaryDate,
      );

  final int nextPs = (existing?.psRevenuePiasters ?? 0) + dPs;
  final int nextLounge = (existing?.loungeRevenuePiasters ?? 0) + dLounge;
  final int nextTourn = (existing?.tournamentRevenuePiasters ?? 0) + dTourn;
  final int nextCollected =
      (existing?.creditCollectedPiasters ?? 0) + dCollected;
  final int nextCogs = (existing?.cogsPiasters ?? 0) + dCogs;
  final int nextExp = (existing?.expensesPiasters ?? 0) + dExpenses;
  final int nextSal = (existing?.salariesPiasters ?? 0) + dSalaries;
  final int nextWaste = (existing?.wastePiasters ?? 0) + dWaste;
  // Preserve prior cash-variance delta directly against net profit without
  // breaking the 1:1 cloud schema column set.
  final int prevNet = existing?.netProfitPiasters ?? 0;
  final int deltaNet =
      (dPs + dLounge + dTourn) -
      (dCogs + dExpenses + dSalaries + dWaste + dCashVariance);
  final int nextNetProfit = prevNet + deltaNet;
  final int nextSessions = (existing?.sessionsCount ?? 0) + sessionsCountDelta;
  final int nextLoungeCount = (existing?.loungeCount ?? 0) + loungeCountDelta;

  if (existing == null) {
    await db.accountingDao.insertDailySummary(
      DailyFinancialSummariesCompanion.insert(
        id: newId(),
        tenantId: tenantId,
        branchId: Value<String?>(branchId),
        summaryDate: summaryDate,
        psRevenuePiasters: Value<int>(nextPs),
        loungeRevenuePiasters: Value<int>(nextLounge),
        tournamentRevenuePiasters: Value<int>(nextTourn),
        creditCollectedPiasters: Value<int>(nextCollected),
        cogsPiasters: Value<int>(nextCogs),
        expensesPiasters: Value<int>(nextExp),
        salariesPiasters: Value<int>(nextSal),
        wastePiasters: Value<int>(nextWaste),
        netProfitPiasters: Value<int>(nextNetProfit),
        sessionsCount: Value<int>(nextSessions),
        loungeCount: Value<int>(nextLoungeCount),
        createdAt: Value<DateTime>(nowUtc.toUtc()),
        updatedAt: Value<DateTime>(nowUtc.toUtc()),
      ),
    );
  } else {
    await db.accountingDao.updateDailySummary(
      tenantId,
      existing.id,
      DailyFinancialSummariesCompanion(
        psRevenuePiasters: Value<int>(nextPs),
        loungeRevenuePiasters: Value<int>(nextLounge),
        tournamentRevenuePiasters: Value<int>(nextTourn),
        creditCollectedPiasters: Value<int>(nextCollected),
        cogsPiasters: Value<int>(nextCogs),
        expensesPiasters: Value<int>(nextExp),
        salariesPiasters: Value<int>(nextSal),
        wastePiasters: Value<int>(nextWaste),
        netProfitPiasters: Value<int>(nextNetProfit),
        sessionsCount: Value<int>(nextSessions),
        loungeCount: Value<int>(nextLoungeCount),
        updatedAt: Value<DateTime>(nowUtc.toUtc()),
      ),
    );
  }
}
