import 'package:classico_pro/core/accounting/accounting_exception.dart';
import 'package:classico_pro/core/accounting/posting_service.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/transfers/sale_posting_helpers.dart';
import 'package:classico_pro/core/transfers/transfer_models.dart';
import 'package:drift/drift.dart';

/// `lounge → room`: moves all or exact selected items preserving price
/// snapshots. Blocks moving `room_time` lines back onto a room (fixes S3-H3).
Future<TransferResult> executeLoungeToSessionTransfer({
  required AppDatabase db,
  required PostingService posting,
  required String tenantId,
  required String sourceLoungeInvoiceId,
  required String targetSessionId,
  required String processedByUserId,
  Set<String>? selectedItemIds,
  DateTime? nowUtc,
}) async {
  SalePostingHelpers.requireActor(processedByUserId);
  final DateTime whenUtc = (nowUtc ?? DateTime.now()).toUtc();
  late TransferResult result;

  await db.transaction(() async {
    final LoungeInvoiceRow? inv = await db.operationsDao.getLoungeInvoice(
      tenantId,
      sourceLoungeInvoiceId,
    );
    if (inv == null || inv.deletedAt != null || inv.status != 'open') {
      throw const AccountingException(
        'INVALID_LOUNGE_INVOICE',
        'فاتورة الصالة غير مفتوحة أو غير موجودة.',
      );
    }
    final SessionRow? target = await db.operationsDao.getSession(
      tenantId,
      targetSessionId,
    );
    if (target == null ||
        target.deletedAt != null ||
        target.status != 'running') {
      throw const AccountingException(
        'INVALID_TARGET_SESSION',
        'الجلسة الهدف غير نشطة أو غير موجودة.',
      );
    }

    final List<LoungeInvoiceItemRow> allItems = await db.operationsDao
        .listLoungeInvoiceItems(tenantId, sourceLoungeInvoiceId);
    final List<LoungeInvoiceItemRow> itemsToMove = selectedItemIds == null
        ? allItems
        : allItems
              .where((LoungeInvoiceItemRow i) => selectedItemIds.contains(i.id))
              .toList(growable: false);
    if (itemsToMove.isEmpty) {
      throw const AccountingException(
        'NO_ITEMS_TO_TRANSFER',
        'لا توجد طلبات محددة للترحيل.',
      );
    }
    if (selectedItemIds != null &&
        itemsToMove.length != selectedItemIds.length) {
      throw const AccountingException(
        'UNKNOWN_ITEM_SELECTED',
        'بعض الطلبات المحددة غير موجودة في الفاتورة المصدر.',
      );
    }

    int movedTotal = 0;
    for (final LoungeInvoiceItemRow item in itemsToMove) {
      if (item.menuItemId == null &&
          SalePostingHelpers.isRoomTimeMarker(item.modifiersJson)) {
        throw const AccountingException(
          'CANNOT_TRANSFER_ROOM_TIME',
          'لا يمكن ترحيل بند وقت غرفة سابقة إلى جلسة نشطة أخرى.',
        );
      }
      await db.operationsDao.insertSessionOrder(
        SessionOrdersCompanion.insert(
          id: posting.newId(),
          tenantId: tenantId,
          sessionId: target.id,
          menuItemId: Value<String?>(item.menuItemId),
          itemNameSnapshot: item.itemNameSnapshot,
          unitPricePiasters: item.unitPricePiasters,
          qty: item.qty,
          totalPiasters: item.totalPiasters,
          modifiersJson: Value<String>(item.modifiersJson),
          originInvoiceId: Value<String?>(inv.id),
          processedByUserId: Value<String?>(
            item.processedByUserId ?? processedByUserId,
          ),
          createdAt: Value<DateTime>(whenUtc),
          updatedAt: Value<DateTime>(whenUtc),
        ),
      );
      await db.operationsDao.softDeleteLoungeInvoiceItem(
        tenantId,
        item.id,
        whenUtc,
      );
      movedTotal += item.totalPiasters;
    }

    final int remTotal = await db.operationsDao.recomputeLoungeInvoiceTotal(
      tenantId,
      inv.id,
    );
    final List<LoungeInvoiceItemRow> remItems = await db.operationsDao
        .listLoungeInvoiceItems(tenantId, inv.id);
    await db.operationsDao.updateLoungeInvoice(
      tenantId,
      inv.id,
      LoungeInvoicesCompanion(
        totalPiasters: Value<int>(remTotal),
        status: Value<String>(remItems.isEmpty ? 'transferred' : 'open'),
        paymentStatus: Value<String>(
          remItems.isEmpty ? 'transferred' : 'open',
        ),
        closedAt: Value<DateTime?>(remItems.isEmpty ? whenUtc : null),
        processedByUserId: Value<String?>(processedByUserId),
        version: Value<int>(inv.version + 1),
        updatedAt: Value<DateTime>(whenUtc),
      ),
    );

    final int targetOrders = await db.operationsDao.recomputeSessionOrdersTotal(
      tenantId,
      target.id,
    );
    await db.operationsDao.updateSession(
      tenantId,
      target.id,
      SessionsCompanion(
        ordersTotalPiasters: Value<int>(targetOrders),
        totalPiasters: Value<int>(target.timeCostPiasters + targetOrders),
        version: Value<int>(target.version + 1),
        updatedAt: Value<DateTime>(whenUtc),
      ),
    );

    final String auditId = await posting.writeAuditLog(
      tenantId: tenantId,
      branchId: inv.branchId,
      actorUserId: processedByUserId,
      action: 'lounge_transferred_to_session',
      entityType: 'lounge_invoice',
      entityId: inv.id,
      summary:
          'ترحيل ${itemsToMove.length} طلب من ${inv.tableLabel} إلى ${target.gamingDeviceName}',
      createdAtUtc: whenUtc,
    );

    result = TransferResult(
      sourceId: inv.id,
      destinationId: target.id,
      movedLineCount: itemsToMove.length,
      movedTotalPiasters: movedTotal,
      auditLogId: auditId,
    );
  });
  return result;
}
