import 'package:classico_pro/core/accounting/accounting_exception.dart';

/// Modes for transferring a gaming room session to the lounge.
enum RoomToLoungeMode {
  /// Move selected (or all) `session_orders` while keeping the room running.
  ordersOnly,

  /// Stop the room, compute time cost, and move time line + all orders to the
  /// target lounge invoice.
  fullSessionClose,
}

/// Payment allocation for cash, instapay, wallet, split, or credit settlement.
class PaymentSplit {
  const PaymentSplit({
    this.cashPiasters = 0,
    this.instapayPiasters = 0,
    this.walletPiasters = 0,
    this.creditPiasters = 0,
  });

  factory PaymentSplit.cash(int total) => PaymentSplit(cashPiasters: total);
  factory PaymentSplit.instapay(int total) =>
      PaymentSplit(instapayPiasters: total);
  factory PaymentSplit.wallet(int total) => PaymentSplit(walletPiasters: total);
  factory PaymentSplit.credit(int total) => PaymentSplit(creditPiasters: total);

  final int cashPiasters;
  final int instapayPiasters;
  final int walletPiasters;
  final int creditPiasters;

  int get totalPiasters =>
      cashPiasters + instapayPiasters + walletPiasters + creditPiasters;

  int get digitalPiasters => instapayPiasters + walletPiasters;

  /// Resolves the canonical `payment_status` stored on sessions/lounge rows.
  String get paymentStatus {
    final int nonZeroCount = <int>[
      cashPiasters,
      instapayPiasters,
      walletPiasters,
      creditPiasters,
    ].where((int v) => v > 0).length;
    if (nonZeroCount == 0) return 'cash';
    if (nonZeroCount > 1) return 'split';
    if (creditPiasters > 0) return 'credit';
    if (instapayPiasters > 0) return 'instapay';
    if (walletPiasters > 0) return 'wallet';
    return 'cash';
  }

  void validateAgainst(int expectedTotalPiasters) {
    if (cashPiasters < 0 ||
        instapayPiasters < 0 ||
        walletPiasters < 0 ||
        creditPiasters < 0) {
      throw const AccountingException(
        'NEGATIVE_PAYMENT',
        'لا يمكن إدخال مبلغ دفع سالب.',
      );
    }
    if (totalPiasters != expectedTotalPiasters) {
      throw AccountingException(
        'PAYMENT_MISMATCH',
        'مجموع الدفعات ($totalPiasters) لا يطابق الإجمالي ($expectedTotalPiasters).',
      );
    }
  }
}

class TransferResult {
  const TransferResult({
    required this.sourceId,
    required this.destinationId,
    required this.movedLineCount,
    this.movedTotalPiasters = 0,
    this.journalEntryId,
    this.auditLogId,
  });

  final String sourceId;
  final String destinationId;
  final int movedLineCount;
  final int movedTotalPiasters;
  final String? journalEntryId;
  final String? auditLogId;
}

class SettlementResult {
  const SettlementResult({
    required this.entityId,
    required this.totalPiasters,
    required this.timeRevenuePiasters,
    required this.cafeRevenuePiasters,
    required this.cogsPiasters,
    required this.paymentStatus,
    this.journalEntryId,
    this.customerLedgerIds = const <String>[],
  });

  final String entityId;
  final int totalPiasters;
  final int timeRevenuePiasters;
  final int cafeRevenuePiasters;
  final int cogsPiasters;
  final String paymentStatus;
  final String? journalEntryId;
  final List<String> customerLedgerIds;
}

class CustomerDebtResult {
  const CustomerDebtResult({
    required this.loungeInvoiceId,
    required this.journalEntryId,
    required this.customerLedgerId,
    required this.newBalancePiasters,
    required this.cogsPiasters,
  });

  final String loungeInvoiceId;
  final String journalEntryId;
  final String customerLedgerId;
  final int newBalancePiasters;
  final int cogsPiasters;
}
