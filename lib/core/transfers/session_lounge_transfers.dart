import 'package:classico_pro/core/accounting/accounting_exception.dart';
import 'package:classico_pro/core/accounting/posting_service.dart';
import 'package:classico_pro/core/accounting/room_pricing_calculator.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/transfers/room_to_lounge_transfer.dart';
import 'package:classico_pro/core/transfers/sale_posting_helpers.dart';
import 'package:classico_pro/core/transfers/transfer_models.dart';
import 'package:drift/drift.dart';

/// Atomic room ↔ room, lounge → room, and room → lounge transfers preserving
/// exact line-item price snapshots, origin references, and audit logs.
class SessionLoungeTransfers {
  const SessionLoungeTransfers({required this.db, required this.posting});

  final AppDatabase db;
  final PostingService posting;

  /// `room → room`: transfers running session + orders without losing a second.
  Future<TransferResult> transferSessionToSession({
    required String tenantId,
    required String sourceSessionId,
    required String targetDeviceId,
    required String processedByUserId,
    DateTime? nowUtc,
  }) async {
    SalePostingHelpers.requireActor(processedByUserId);
    final DateTime whenUtc = (nowUtc ?? DateTime.now()).toUtc();
    late TransferResult result;

    await db.transaction(() async {
      final SessionRow? source = await db.operationsDao.getSession(
        tenantId,
        sourceSessionId,
      );
      if (source == null ||
          source.deletedAt != null ||
          source.status != 'running') {
        throw const AccountingException(
          'INVALID_SOURCE_SESSION',
          'الجلسة المصدر غير نشطة أو غير موجودة.',
        );
      }
      if (source.gamingDeviceId == targetDeviceId) {
        throw const AccountingException(
          'SAME_DEVICE_TRANSFER',
          'لا يمكن نقل الجلسة إلى نفس الجهاز.',
        );
      }
      final GamingDeviceRow? targetDevice = await db.operationsDao
          .getGamingDevice(tenantId, targetDeviceId);
      if (targetDevice == null ||
          targetDevice.deletedAt != null ||
          !targetDevice.isActive) {
        throw const AccountingException(
          'TARGET_DEVICE_NOT_FOUND',
          'الجهاز الهدف غير موجود أو معطّل.',
        );
      }
      if (source.branchId != null &&
          targetDevice.branchId != null &&
          source.branchId != targetDevice.branchId) {
        throw const AccountingException(
          'CROSS_BRANCH_TRANSFER',
          'لا يمكن نقل الجلسة بين فرعين مختلفين.',
        );
      }
      final SessionRow? busy = await db.operationsDao.findRunningSessionOnDevice(
        tenantId,
        targetDeviceId,
      );
      if (busy != null) {
        throw const AccountingException(
          'TARGET_DEVICE_BUSY',
          'الجهاز الهدف مشغول بجلسة نشطة حالياً.',
        );
      }

      final int elapsedBeforeTransfer = RoomPricingCalculator.computeUsedSeconds(
        startTimeUtc: source.startTimeUtc,
        nowUtc: whenUtc,
      );
      final List<SessionOrderRow> orders = await db.operationsDao
          .listSessionOrders(tenantId, sourceSessionId);
      final String newSessionId = posting.newId();
      int ordersTotal = 0;

      await db.operationsDao.insertSession(
        SessionsCompanion.insert(
          id: newSessionId,
          tenantId: tenantId,
          branchId: Value<String?>(targetDevice.branchId ?? source.branchId),
          gamingDeviceId: targetDevice.id,
          gamingDeviceName: targetDevice.name,
          pricingTypeId: Value<String?>(source.pricingTypeId),
          pricingTypeName: Value<String>(source.pricingTypeName),
          status: const Value<String>('running'),
          startTimeUtc: source.startTimeUtc.toUtc(),
          hourlyRatePiasters: source.hourlyRatePiasters,
          prepaidSeconds: Value<int>(source.prepaidSeconds),
          originSessionId: Value<String?>(source.id),
          processedByUserId: Value<String?>(processedByUserId),
          notes: Value<String?>(source.notes),
          createdAt: Value<DateTime>(whenUtc),
          updatedAt: Value<DateTime>(whenUtc),
        ),
      );

      for (final SessionOrderRow o in orders) {
        await db.operationsDao.insertSessionOrder(
          SessionOrdersCompanion.insert(
            id: posting.newId(),
            tenantId: tenantId,
            sessionId: newSessionId,
            menuItemId: Value<String?>(o.menuItemId),
            itemNameSnapshot: o.itemNameSnapshot,
            unitPricePiasters: o.unitPricePiasters,
            qty: o.qty,
            totalPiasters: o.totalPiasters,
            modifiersJson: Value<String>(o.modifiersJson),
            originInvoiceId: Value<String?>(o.originInvoiceId),
            processedByUserId: Value<String?>(
              o.processedByUserId ?? processedByUserId,
            ),
            createdAt: Value<DateTime>(whenUtc),
            updatedAt: Value<DateTime>(whenUtc),
          ),
        );
        await db.operationsDao.softDeleteSessionOrder(tenantId, o.id, whenUtc);
        ordersTotal += o.totalPiasters;
      }

      await db.operationsDao.updateSession(
        tenantId,
        newSessionId,
        SessionsCompanion(
          ordersTotalPiasters: Value<int>(ordersTotal),
          totalPiasters: Value<int>(ordersTotal),
          updatedAt: Value<DateTime>(whenUtc),
        ),
      );
      await db.operationsDao.updateSession(
        tenantId,
        source.id,
        SessionsCompanion(
          status: const Value<String>('transferred'),
          paymentStatus: const Value<String>('transferred'),
          endTimeUtc: Value<DateTime>(whenUtc),
          usedSeconds: Value<int>(elapsedBeforeTransfer),
          ordersTotalPiasters: const Value<int>(0),
          timeCostPiasters: const Value<int>(0),
          totalPiasters: const Value<int>(0),
          destinationRef: Value<String>('session:$newSessionId'),
          processedByUserId: Value<String?>(processedByUserId),
          version: Value<int>(source.version + 1),
          updatedAt: Value<DateTime>(whenUtc),
        ),
      );

      final String auditId = await posting.writeAuditLog(
        tenantId: tenantId,
        branchId: source.branchId,
        actorUserId: processedByUserId,
        action: 'session_transferred',
        entityType: 'session',
        entityId: newSessionId,
        summary:
            'نقل جلسة ${source.gamingDeviceName} إلى ${targetDevice.name} (${orders.length} طلب)',
        createdAtUtc: whenUtc,
      );

      result = TransferResult(
        sourceId: source.id,
        destinationId: newSessionId,
        movedLineCount: orders.length,
        movedTotalPiasters: ordersTotal,
        auditLogId: auditId,
      );
    });
    return result;
  }

  /// `lounge → room`: moves all or exact selected items preserving price
  /// snapshots. Blocks moving `room_time` lines back onto a room (fixes S3-H3).
  Future<TransferResult> transferLoungeToSession({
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

      final int targetOrders = await db.operationsDao
          .recomputeSessionOrdersTotal(tenantId, target.id);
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

  Future<TransferResult> transferSessionToLounge({
    required String tenantId,
    required String sourceSessionId,
    String? targetLoungeInvoiceId,
    String? newTableLabel,
    required RoomToLoungeMode mode,
    required String processedByUserId,
    Set<String>? selectedOrderIds,
    DateTime? nowUtc,
  }) => executeSessionToLoungeTransfer(
    db: db,
    posting: posting,
    tenantId: tenantId,
    sourceSessionId: sourceSessionId,
    targetLoungeInvoiceId: targetLoungeInvoiceId,
    newTableLabel: newTableLabel,
    mode: mode,
    processedByUserId: processedByUserId,
    selectedOrderIds: selectedOrderIds,
    nowUtc: nowUtc,
  );
}
