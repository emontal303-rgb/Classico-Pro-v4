import 'package:classico_pro/core/accounting/accounting_exception.dart';
import 'package:classico_pro/core/accounting/posting_service.dart';
import 'package:classico_pro/core/accounting/room_pricing_calculator.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/inventory/inventory_bom_service.dart';
import 'package:classico_pro/core/inventory/recipe_models.dart';
import 'package:classico_pro/core/transfers/sale_posting_helpers.dart';
import 'package:classico_pro/core/transfers/transfer_models.dart';
import 'package:drift/drift.dart';

/// Unified gaming room & lounge checkout engine (cash, instapay, wallet,
/// split, or credit) posting COGS even on `0.00 ج` complimentary BOM bills
/// and counting distinct transferred `sessions_count` accurately.
class InvoiceSettlementService {
  InvoiceSettlementService({
    required this.db,
    required this.posting,
    required this.inventory,
  });

  final AppDatabase db;
  final PostingService posting;
  final InventoryBomService inventory;

  Future<void> ensureDefaultPricingTypes(String tenantId) async {
    final List<DevicePricingTypeRow> existing = await db.operationsDao
        .listPricingTypes(tenantId);
    if (existing.isNotEmpty) return;
    final DateTime nowUtc = DateTime.now().toUtc();
    for (final DefaultPricingTypeDef def
        in RoomPricingCalculator.defaultPricingTypes) {
      await db.operationsDao.insertPricingType(
        DevicePricingTypesCompanion.insert(
          id: posting.newId(),
          tenantId: tenantId,
          name: def.name,
          hourlyRatePiasters: Value<int>(def.hourlyRatePiasters),
          category: Value<String>(def.category),
          sortOrder: Value<int>(def.sortOrder),
          createdAt: Value<DateTime>(nowUtc),
          updatedAt: Value<DateTime>(nowUtc),
        ),
      );
    }
  }

  Future<SettlementResult> settleSession({
    required String tenantId,
    required String sessionId,
    required PaymentSplit split,
    required String processedByUserId,
    String? customerId,
    bool overrideCreditLimit = false,
    DateTime? nowUtc,
  }) async {
    SalePostingHelpers.requireActor(processedByUserId);
    final DateTime whenUtc = (nowUtc ?? DateTime.now()).toUtc();
    late SettlementResult result;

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
      split.validateAgainst(grandTotal);
      if (split.creditPiasters > 0) {
        await SalePostingHelpers.requireCreditCustomer(
          db: db,
          tenantId: tenantId,
          customerId: customerId,
          addDebtPiasters: split.creditPiasters,
          overrideCreditLimit: overrideCreditLimit,
        );
      }

      final StockDeductionResult stockRes = await inventory.deductOrderLines(
        tenantId: tenantId,
        branchId: session.branchId,
        lines: deductions,
        sourceEntityType: 'session',
        sourceEntityId: session.id,
        processedByUserId: processedByUserId,
        occurredAtUtc: whenUtc,
      );

      final String? journalId =
          (grandTotal > 0 || stockRes.totalCogsPiasters > 0)
          ? await posting.postEntry(
              tenantId: tenantId,
              branchId: session.branchId,
              entryKind: split.creditPiasters == grandTotal && grandTotal > 0
                  ? 'credit_sale'
                  : 'session_sale',
              sourceEntityType: 'session',
              sourceEntityId: session.id,
              processedByUserId: processedByUserId,
              memo: 'تحصيل جلسة ${session.gamingDeviceName}',
              postedAtUtc: whenUtc,
              sessionsCountDelta: 1,
              lines: SalePostingHelpers.buildSaleJournalLines(
                split: split,
                psRevenue: snap.timeCostPiasters,
                cafeRevenue: ordersTotal,
                cogs: stockRes.totalCogsPiasters,
              ),
            )
          : null;

      final List<String> ledgerIds = <String>[];
      if (split.creditPiasters > 0) {
        final ({String ledgerId, int newBalancePiasters}) row = await posting
            .appendCustomerLedger(
              tenantId: tenantId,
              branchId: session.branchId,
              customerId: customerId!,
              entryType: 'debt_session',
              amountPiasters: split.creditPiasters,
              processedByUserId: processedByUserId,
              sourceEntityType: 'session',
              sourceEntityId: session.id,
              description: 'متبقي آجل جلسة ${session.gamingDeviceName}',
              postedAtUtc: whenUtc,
            );
        ledgerIds.add(row.ledgerId);
      }

      await db.operationsDao.updateSession(
        tenantId,
        session.id,
        SessionsCompanion(
          status: const Value<String>('closed'),
          paymentStatus: Value<String>(split.paymentStatus),
          customerId: Value<String?>(split.creditPiasters > 0 ? customerId : null),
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

      await posting.writeAuditLog(
        tenantId: tenantId,
        branchId: session.branchId,
        actorUserId: processedByUserId,
        action: 'session_settled',
        entityType: 'session',
        entityId: session.id,
        summary: 'تحصيل جلسة ${session.gamingDeviceName}: $grandTotal قرش (${split.paymentStatus})',
        createdAtUtc: whenUtc,
      );

      result = SettlementResult(
        entityId: session.id,
        totalPiasters: grandTotal,
        timeRevenuePiasters: snap.timeCostPiasters,
        cafeRevenuePiasters: ordersTotal,
        cogsPiasters: stockRes.totalCogsPiasters,
        paymentStatus: split.paymentStatus,
        journalEntryId: journalId,
        customerLedgerIds: ledgerIds,
      );
    });
    return result;
  }

  Future<SettlementResult> settleLoungeInvoice({
    required String tenantId,
    required String loungeInvoiceId,
    required PaymentSplit split,
    required String processedByUserId,
    String? customerId,
    bool overrideCreditLimit = false,
    DateTime? nowUtc,
  }) async {
    SalePostingHelpers.requireActor(processedByUserId);
    final DateTime whenUtc = (nowUtc ?? DateTime.now()).toUtc();
    late SettlementResult result;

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
      split.validateAgainst(grandTotal);
      if (split.creditPiasters > 0) {
        await SalePostingHelpers.requireCreditCustomer(
          db: db,
          tenantId: tenantId,
          customerId: customerId,
          addDebtPiasters: split.creditPiasters,
          overrideCreditLimit: overrideCreditLimit,
        );
      }

      final StockDeductionResult stockRes = await inventory.deductOrderLines(
        tenantId: tenantId,
        branchId: inv.branchId,
        lines: deductions,
        sourceEntityType: 'lounge_invoice',
        sourceEntityId: inv.id,
        processedByUserId: processedByUserId,
        occurredAtUtc: whenUtc,
      );

      final String? journalId =
          (grandTotal > 0 || stockRes.totalCogsPiasters > 0)
          ? await posting.postEntry(
              tenantId: tenantId,
              branchId: inv.branchId,
              entryKind: split.creditPiasters == grandTotal && grandTotal > 0
                  ? 'credit_sale'
                  : 'lounge_sale',
              sourceEntityType: 'lounge_invoice',
              sourceEntityId: inv.id,
              processedByUserId: processedByUserId,
              memo: 'تحصيل صالة ${inv.tableLabel}',
              postedAtUtc: whenUtc,
              sessionsCountDelta: distinctRoomSessions.length,
              loungeCountDelta: cafeRev > 0 ? 1 : 0,
              lines: SalePostingHelpers.buildSaleJournalLines(
                split: split,
                psRevenue: timeRev,
                cafeRevenue: cafeRev,
                cogs: stockRes.totalCogsPiasters,
              ),
            )
          : null;

      final List<String> ledgerIds = <String>[];
      if (split.creditPiasters > 0) {
        final ({String ledgerId, int newBalancePiasters}) row = await posting
            .appendCustomerLedger(
              tenantId: tenantId,
              branchId: inv.branchId,
              customerId: customerId!,
              entryType: 'debt_lounge',
              amountPiasters: split.creditPiasters,
              processedByUserId: processedByUserId,
              sourceEntityType: 'lounge_invoice',
              sourceEntityId: inv.id,
              description: 'متبقي آجل صالة ${inv.tableLabel}',
              postedAtUtc: whenUtc,
            );
        ledgerIds.add(row.ledgerId);
      }

      await db.operationsDao.updateLoungeInvoice(
        tenantId,
        inv.id,
        LoungeInvoicesCompanion(
          status: const Value<String>('closed'),
          paymentStatus: Value<String>(split.paymentStatus),
          totalPiasters: Value<int>(grandTotal),
          paidCashPiasters: Value<int>(split.cashPiasters),
          paidDigitalPiasters: Value<int>(split.digitalPiasters),
          customerId: Value<String?>(split.creditPiasters > 0 ? customerId : null),
          closedAt: Value<DateTime>(whenUtc),
          processedByUserId: Value<String?>(processedByUserId),
          version: Value<int>(inv.version + 1),
          updatedAt: Value<DateTime>(whenUtc),
        ),
      );

      await posting.writeAuditLog(
        tenantId: tenantId,
        branchId: inv.branchId,
        actorUserId: processedByUserId,
        action: 'lounge_settled',
        entityType: 'lounge_invoice',
        entityId: inv.id,
        summary: 'تحصيل صالة ${inv.tableLabel}: $grandTotal قرش (${split.paymentStatus})',
        createdAtUtc: whenUtc,
      );

      result = SettlementResult(
        entityId: inv.id,
        totalPiasters: grandTotal,
        timeRevenuePiasters: timeRev,
        cafeRevenuePiasters: cafeRev,
        cogsPiasters: stockRes.totalCogsPiasters,
        paymentStatus: split.paymentStatus,
        journalEntryId: journalId,
        customerLedgerIds: ledgerIds,
      );
    });
    return result;
  }
}
