import 'package:classico_pro/core/accounting/accounting_exception.dart';
import 'package:classico_pro/core/accounting/posting_service.dart';
import 'package:classico_pro/core/accounting/room_pricing_calculator.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/inventory/inventory_bom_service.dart';
import 'package:classico_pro/core/inventory/recipe_models.dart';
import 'package:classico_pro/core/transfers/sale_posting_helpers.dart';
import 'package:classico_pro/core/transfers/transfer_models.dart';
import 'package:drift/drift.dart';

/// Transfers running gaming sessions or open lounge invoices to a credit
/// customer account while preserving line items, deducting BOM immediately,
/// posting balanced `credit_sale` journals, splitting `debt_session`/`debt_lounge`,
/// and counting `sessions_count` / `lounge_count` accurately.
class CustomerCreditTransfers {
  const CustomerCreditTransfers({
    required this.db,
    required this.posting,
    required this.inventory,
  });

  final AppDatabase db;
  final PostingService posting;
  final InventoryBomService inventory;

  Future<TransferResult> transferSessionToCustomer({
    required String tenantId,
    required String sessionId,
    required String customerId,
    required String processedByUserId,
    bool overrideCreditLimit = false,
    DateTime? nowUtc,
  }) async {
    SalePostingHelpers.requireActor(processedByUserId);
    final DateTime whenUtc = (nowUtc ?? DateTime.now()).toUtc();
    late TransferResult result;

    await db.transaction(() async {
      final SessionRow? session = await db.operationsDao.getSession(
        tenantId,
        sessionId,
      );
      if (session == null ||
          session.deletedAt != null ||
          session.status != 'running') {
        throw const AccountingException(
          'INVALID_SOURCE_SESSION',
          'الجلسة غير نشطة أو غير موجودة.',
        );
      }
      final RoomTimeSnapshot snap = RoomPricingCalculator.evaluate(
        startTimeUtc: session.startTimeUtc,
        nowUtc: whenUtc,
        hourlyRatePiasters: session.hourlyRatePiasters,
        prepaidSeconds: session.prepaidSeconds,
      );
      final List<SessionOrderRow> orders = await db.operationsDao
          .listSessionOrders(tenantId, session.id);
      int ordersTotal = 0;
      final List<OrderDeductionLine> deductions = <OrderDeductionLine>[];
      for (final SessionOrderRow o in orders) {
        ordersTotal += o.totalPiasters;
        deductions.add(
          OrderDeductionLine(
            menuItemId: o.menuItemId,
            qty: o.qty,
            modifiers: SalePostingHelpers.parseModifiers(o.modifiersJson),
          ),
        );
      }
      final int grandTotal = snap.timeCostPiasters + ordersTotal;
      if (grandTotal <= 0) {
        throw const AccountingException(
          'ZERO_INVOICE',
          'لا يمكن ترحيل فاتورة قيمتها صفر إلى عميل آجل.',
        );
      }

      await SalePostingHelpers.requireCreditCustomer(
        db: db,
        tenantId: tenantId,
        customerId: customerId,
        addDebtPiasters: grandTotal,
        overrideCreditLimit: overrideCreditLimit,
      );

      final StockDeductionResult stockRes = await inventory.deductOrderLines(
        tenantId: tenantId,
        branchId: session.branchId,
        lines: deductions,
        sourceEntityType: 'session',
        sourceEntityId: session.id,
        processedByUserId: processedByUserId,
        occurredAtUtc: whenUtc,
      );

      final String journalId = await posting.postEntry(
        tenantId: tenantId,
        branchId: session.branchId,
        entryKind: 'credit_sale',
        sourceEntityType: 'session',
        sourceEntityId: session.id,
        processedByUserId: processedByUserId,
        memo: 'ترحيل جلسة ${session.gamingDeviceName} آجل',
        postedAtUtc: whenUtc,
        sessionsCountDelta: 1,
        lines: SalePostingHelpers.buildSaleJournalLines(
          split: PaymentSplit.credit(grandTotal),
          psRevenue: snap.timeCostPiasters,
          cafeRevenue: ordersTotal,
          cogs: stockRes.totalCogsPiasters,
        ),
      );

      if (snap.timeCostPiasters > 0) {
        await posting.appendCustomerLedger(
          tenantId: tenantId,
          branchId: session.branchId,
          customerId: customerId,
          entryType: 'debt_session',
          amountPiasters: snap.timeCostPiasters,
          processedByUserId: processedByUserId,
          sourceEntityType: 'session',
          sourceEntityId: session.id,
          description:
              'وقت ${session.gamingDeviceName} (${RoomPricingCalculator.formatDuration(snap.usedSeconds)})',
          postedAtUtc: whenUtc,
        );
      }
      if (ordersTotal > 0) {
        final String itemsDesc = orders
            .map((SessionOrderRow o) => '${o.itemNameSnapshot} ×${o.qty}')
            .join('، ');
        await posting.appendCustomerLedger(
          tenantId: tenantId,
          branchId: session.branchId,
          customerId: customerId,
          entryType: 'debt_order',
          amountPiasters: ordersTotal,
          processedByUserId: processedByUserId,
          sourceEntityType: 'session',
          sourceEntityId: session.id,
          description: 'طلبات ${session.gamingDeviceName}: $itemsDesc',
          postedAtUtc: whenUtc,
        );
      }

      await db.operationsDao.updateSession(
        tenantId,
        session.id,
        SessionsCompanion(
          status: const Value<String>('closed'),
          paymentStatus: const Value<String>('credit'),
          customerId: Value<String?>(customerId),
          endTimeUtc: Value<DateTime>(whenUtc),
          usedSeconds: Value<int>(snap.usedSeconds),
          timeCostPiasters: Value<int>(snap.timeCostPiasters),
          ordersTotalPiasters: Value<int>(ordersTotal),
          totalPiasters: Value<int>(grandTotal),
          processedByUserId: Value<String?>(processedByUserId),
          version: Value<int>(session.version + 1),
          updatedAt: Value<DateTime>(whenUtc),
        ),
      );

      final String auditId = await posting.writeAuditLog(
        tenantId: tenantId,
        branchId: session.branchId,
        actorUserId: processedByUserId,
        action: 'session_transferred_to_customer',
        entityType: 'session',
        entityId: session.id,
        summary: 'ترحيل جلسة ${session.gamingDeviceName} إلى عميل آجل $customerId',
        createdAtUtc: whenUtc,
      );

      result = TransferResult(
        sourceId: session.id,
        destinationId: customerId,
        movedLineCount: orders.length + (snap.timeCostPiasters > 0 ? 1 : 0),
        movedTotalPiasters: grandTotal,
        journalEntryId: journalId,
        auditLogId: auditId,
      );
    });
    return result;
  }

  Future<TransferResult> transferLoungeToCustomer({
    required String tenantId,
    required String loungeInvoiceId,
    required String customerId,
    required String processedByUserId,
    bool overrideCreditLimit = false,
    DateTime? nowUtc,
  }) async {
    SalePostingHelpers.requireActor(processedByUserId);
    final DateTime whenUtc = (nowUtc ?? DateTime.now()).toUtc();
    late TransferResult result;

    await db.transaction(() async {
      final LoungeInvoiceRow? inv = await db.operationsDao.getLoungeInvoice(
        tenantId,
        loungeInvoiceId,
      );
      if (inv == null || inv.deletedAt != null || inv.status != 'open') {
        throw const AccountingException(
          'INVALID_LOUNGE_INVOICE',
          'فاتورة الصالة غير مفتوحة أو غير موجودة.',
        );
      }
      final List<LoungeInvoiceItemRow> items = await db.operationsDao
          .listLoungeInvoiceItems(tenantId, inv.id);
      int timeRev = 0;
      int cafeRev = 0;
      final Set<String> distinctRoomSessions = <String>{};
      final List<OrderDeductionLine> deductions = <OrderDeductionLine>[];
      for (final LoungeInvoiceItemRow item in items) {
        if (item.menuItemId == null &&
            SalePostingHelpers.isRoomTimeMarker(item.modifiersJson)) {
          timeRev += item.totalPiasters;
          if (item.originSessionId != null) {
            distinctRoomSessions.add(item.originSessionId!);
          }
        } else {
          cafeRev += item.totalPiasters;
          deductions.add(
            OrderDeductionLine(
              menuItemId: item.menuItemId,
              qty: item.qty,
              modifiers: SalePostingHelpers.parseModifiers(item.modifiersJson),
            ),
          );
        }
      }
      final int grandTotal = timeRev + cafeRev;
      if (grandTotal <= 0) {
        throw const AccountingException(
          'ZERO_INVOICE',
          'لا يمكن ترحيل فاتورة قيمتها صفر إلى عميل آجل.',
        );
      }

      await SalePostingHelpers.requireCreditCustomer(
        db: db,
        tenantId: tenantId,
        customerId: customerId,
        addDebtPiasters: grandTotal,
        overrideCreditLimit: overrideCreditLimit,
      );

      final StockDeductionResult stockRes = await inventory.deductOrderLines(
        tenantId: tenantId,
        branchId: inv.branchId,
        lines: deductions,
        sourceEntityType: 'lounge_invoice',
        sourceEntityId: inv.id,
        processedByUserId: processedByUserId,
        occurredAtUtc: whenUtc,
      );

      final String journalId = await posting.postEntry(
        tenantId: tenantId,
        branchId: inv.branchId,
        entryKind: 'credit_sale',
        sourceEntityType: 'lounge_invoice',
        sourceEntityId: inv.id,
        processedByUserId: processedByUserId,
        memo: 'ترحيل صالة ${inv.tableLabel} آجل',
        postedAtUtc: whenUtc,
        sessionsCountDelta: distinctRoomSessions.length,
        loungeCountDelta: cafeRev > 0 ? 1 : 0,
        lines: SalePostingHelpers.buildSaleJournalLines(
          split: PaymentSplit.credit(grandTotal),
          psRevenue: timeRev,
          cafeRevenue: cafeRev,
          cogs: stockRes.totalCogsPiasters,
        ),
      );

      if (timeRev > 0) {
        await posting.appendCustomerLedger(
          tenantId: tenantId,
          branchId: inv.branchId,
          customerId: customerId,
          entryType: 'debt_session',
          amountPiasters: timeRev,
          processedByUserId: processedByUserId,
          sourceEntityType: 'lounge_invoice',
          sourceEntityId: inv.id,
          description: 'وقت أجهزة محوّل إلى ${inv.tableLabel}',
          postedAtUtc: whenUtc,
        );
      }
      if (cafeRev > 0) {
        final String itemsDesc = items
            .where(
              (LoungeInvoiceItemRow i) =>
                  !(i.menuItemId == null &&
                      SalePostingHelpers.isRoomTimeMarker(i.modifiersJson)),
            )
            .map((LoungeInvoiceItemRow i) => '${i.itemNameSnapshot} ×${i.qty}')
            .join('، ');
        await posting.appendCustomerLedger(
          tenantId: tenantId,
          branchId: inv.branchId,
          customerId: customerId,
          entryType: 'debt_lounge',
          amountPiasters: cafeRev,
          processedByUserId: processedByUserId,
          sourceEntityType: 'lounge_invoice',
          sourceEntityId: inv.id,
          description: 'فاتورة صالة ${inv.tableLabel}: $itemsDesc',
          postedAtUtc: whenUtc,
        );
      }

      await db.operationsDao.updateLoungeInvoice(
        tenantId,
        inv.id,
        LoungeInvoicesCompanion(
          status: const Value<String>('closed'),
          paymentStatus: const Value<String>('credit'),
          customerId: Value<String?>(customerId),
          totalPiasters: Value<int>(grandTotal),
          closedAt: Value<DateTime>(whenUtc),
          processedByUserId: Value<String?>(processedByUserId),
          version: Value<int>(inv.version + 1),
          updatedAt: Value<DateTime>(whenUtc),
        ),
      );

      final String auditId = await posting.writeAuditLog(
        tenantId: tenantId,
        branchId: inv.branchId,
        actorUserId: processedByUserId,
        action: 'lounge_transferred_to_customer',
        entityType: 'lounge_invoice',
        entityId: inv.id,
        summary: 'ترحيل فاتورة ${inv.tableLabel} إلى عميل آجل $customerId',
        createdAtUtc: whenUtc,
      );

      result = TransferResult(
        sourceId: inv.id,
        destinationId: customerId,
        movedLineCount: items.length,
        movedTotalPiasters: grandTotal,
        journalEntryId: journalId,
        auditLogId: auditId,
      );
    });
    return result;
  }
}
