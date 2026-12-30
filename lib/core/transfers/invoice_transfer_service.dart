import 'package:classico_pro/core/accounting/posting_service.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/inventory/inventory_bom_service.dart';
import 'package:classico_pro/core/transfers/customer_credit_transfers.dart';
import 'package:classico_pro/core/transfers/session_lounge_transfers.dart';
import 'package:classico_pro/core/transfers/transfer_models.dart';

/// Unified bidirectional invoice & session transfer facade matching
/// `docs/FEATURE_AUDIT_V3.md` §12 (`room ↔ room ↔ lounge ↔ credit customer`).
class InvoiceTransferService {
  InvoiceTransferService({
    required AppDatabase db,
    required PostingService posting,
    required InventoryBomService inventory,
  }) : _sessionLounge = SessionLoungeTransfers(db: db, posting: posting),
       _customerCredit = CustomerCreditTransfers(
         db: db,
         posting: posting,
         inventory: inventory,
       );

  final SessionLoungeTransfers _sessionLounge;
  final CustomerCreditTransfers _customerCredit;

  Future<TransferResult> transferSessionToSession({
    required String tenantId,
    required String sourceSessionId,
    required String targetDeviceId,
    required String processedByUserId,
    DateTime? nowUtc,
  }) => _sessionLounge.transferSessionToSession(
    tenantId: tenantId,
    sourceSessionId: sourceSessionId,
    targetDeviceId: targetDeviceId,
    processedByUserId: processedByUserId,
    nowUtc: nowUtc,
  );

  Future<TransferResult> transferLoungeToSession({
    required String tenantId,
    required String sourceLoungeInvoiceId,
    required String targetSessionId,
    required String processedByUserId,
    Set<String>? selectedItemIds,
    DateTime? nowUtc,
  }) => _sessionLounge.transferLoungeToSession(
    tenantId: tenantId,
    sourceLoungeInvoiceId: sourceLoungeInvoiceId,
    targetSessionId: targetSessionId,
    processedByUserId: processedByUserId,
    selectedItemIds: selectedItemIds,
    nowUtc: nowUtc,
  );

  Future<TransferResult> transferSessionToLounge({
    required String tenantId,
    required String sourceSessionId,
    String? targetLoungeInvoiceId,
    String? newTableLabel,
    required RoomToLoungeMode mode,
    required String processedByUserId,
    Set<String>? selectedOrderIds,
    DateTime? nowUtc,
  }) => _sessionLounge.transferSessionToLounge(
    tenantId: tenantId,
    sourceSessionId: sourceSessionId,
    targetLoungeInvoiceId: targetLoungeInvoiceId,
    newTableLabel: newTableLabel,
    mode: mode,
    processedByUserId: processedByUserId,
    selectedOrderIds: selectedOrderIds,
    nowUtc: nowUtc,
  );

  Future<TransferResult> transferSessionToCustomer({
    required String tenantId,
    required String sessionId,
    required String customerId,
    required String processedByUserId,
    bool overrideCreditLimit = false,
    DateTime? nowUtc,
  }) => _customerCredit.transferSessionToCustomer(
    tenantId: tenantId,
    sessionId: sessionId,
    customerId: customerId,
    processedByUserId: processedByUserId,
    overrideCreditLimit: overrideCreditLimit,
    nowUtc: nowUtc,
  );

  Future<TransferResult> transferLoungeToCustomer({
    required String tenantId,
    required String loungeInvoiceId,
    required String customerId,
    required String processedByUserId,
    bool overrideCreditLimit = false,
    DateTime? nowUtc,
  }) => _customerCredit.transferLoungeToCustomer(
    tenantId: tenantId,
    loungeInvoiceId: loungeInvoiceId,
    customerId: customerId,
    processedByUserId: processedByUserId,
    overrideCreditLimit: overrideCreditLimit,
    nowUtc: nowUtc,
  );
}
