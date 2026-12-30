/// Typed domain exception thrown by accounting, inventory, pricing, and
/// invoice transfer engines. Never swallow silently.
class AccountingException implements Exception {
  const AccountingException(this.code, this.message);

  /// Machine-readable invariant code (e.g., `UNBALANCED_JOURNAL_ENTRY`).
  final String code;

  /// Clear Arabic operator-facing message describing why the operation failed.
  final String message;

  @override
  String toString() => 'AccountingException($code): $message';
}
