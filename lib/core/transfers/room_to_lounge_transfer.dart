import 'dart:convert';

import 'package:classico_pro/core/accounting/accounting_exception.dart';
import 'package:classico_pro/core/accounting/posting_service.dart';
import 'package:classico_pro/core/accounting/room_pricing_calculator.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/transfers/sale_posting_helpers.dart';
import 'package:classico_pro/core/transfers/transfer_models.dart';
import 'package:drift/drift.dart';

/// Transfers a running gaming session (orders only or full stop + time line
/// tagged with `room_time` marker for `4010` vs `4020` split) to a lounge bill.
Future<TransferResult> executeSessionToLoungeTransfer({
  required AppDatabase db,
  required PostingService posting,
  required String tenantId,
  required String sourceSessionId,
  String? targetLoungeInvoiceId,
  String? newTableLabel,
  required RoomToLoungeMode mode,
  required String processedByUserId,
  Set<String>? selectedOrderIds,
  DateTime? nowUtc,
}) async {
  SalePostingHelpers.requireActor(processedByUserId);
  if (mode == RoomToLoungeMode.fullSessionClose && selectedOrderIds != null) {
    throw const AccountingException(
      'INVALID_TRANSFER_ARGS',
      'لا يمكن تحديد طلبات جزئية عند إغلاق الجلسة بالكامل للصالة.',
    );
  }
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

    final List<SessionOrderRow> allOrders = await db.operationsDao
        .listSessionOrders(tenantId, source.id);
    final List<SessionOrderRow> toMove =
        mode == RoomToLoungeMode.fullSessionClose || selectedOrderIds == null
        ? allOrders
        : allOrders
              .where((SessionOrderRow o) => selectedOrderIds.contains(o.id))
              .toList(growable: false);

    if (mode == RoomToLoungeMode.ordersOnly && selectedOrderIds != null &&
        toMove.length != selectedOrderIds.length) {
      throw const AccountingException(
        'UNKNOWN_ITEM_SELECTED',
        'بعض الطلبات المحددة غير موجودة في الجلسة المصدر.',
      );
    }

    RoomTimeSnapshot? snap;
    if (mode == RoomToLoungeMode.fullSessionClose) {
      snap = RoomPricingCalculator.evaluate(
        startTimeUtc: source.startTimeUtc,
        nowUtc: whenUtc,
        hourlyRatePiasters: source.hourlyRatePiasters,
        prepaidSeconds: source.prepaidSeconds,
      );
      if (snap.timeCostPiasters == 0 && toMove.isEmpty) {
        throw const AccountingException(
          'EMPTY_SESSION_TRANSFER',
          'لا توجد قيمة وقت أو طلبات لترحيلها إلى فاتورة الصالة.',
        );
      }
    } else if (toMove.isEmpty) {
      throw const AccountingException(
        'NO_ITEMS_TO_TRANSFER',
        'لا توجد طلبات محددة للترحيل إلى الصالة.',
      );
    }

    late String destId;
    if (targetLoungeInvoiceId != null) {
      final LoungeInvoiceRow? existing = await db.operationsDao
          .getLoungeInvoice(tenantId, targetLoungeInvoiceId);
      if (existing == null ||
          existing.deletedAt != null ||
          existing.status != 'open') {
        throw const AccountingException(
          'INVALID_TARGET_LOUNGE',
          'فاتورة الصالة الهدف غير مفتوحة أو غير موجودة.',
        );
      }
      destId = existing.id;
    } else {
      destId = posting.newId();
      await db.operationsDao.insertLoungeInvoice(
        LoungeInvoicesCompanion.insert(
          id: destId,
          tenantId: tenantId,
          branchId: Value<String?>(source.branchId),
          tableLabel: newTableLabel ?? 'محوّل من ${source.gamingDeviceName}',
          originSessionId: Value<String?>(source.id),
          processedByUserId: Value<String?>(processedByUserId),
          createdAt: Value<DateTime>(whenUtc),
          updatedAt: Value<DateTime>(whenUtc),
        ),
      );
    }

    int movedLines = 0;
    int movedTotal = 0;

    if (mode == RoomToLoungeMode.fullSessionClose && snap != null) {
      if (snap.timeCostPiasters > 0) {
        final String dur = RoomPricingCalculator.formatDuration(
          snap.usedSeconds,
        );
        await db.operationsDao.insertLoungeInvoiceItem(
          LoungeInvoiceItemsCompanion.insert(
            id: posting.newId(),
            tenantId: tenantId,
            loungeInvoiceId: destId,
            itemNameSnapshot: 'وقت: ${source.gamingDeviceName} ($dur)',
            unitPricePiasters: snap.timeCostPiasters,
            qty: 1,
            totalPiasters: snap.timeCostPiasters,
            modifiersJson: Value<String>(
              jsonEncode(<Map<String, String>>[
                <String, String>{'type': 'room_time', 'session_id': source.id},
              ]),
            ),
            originSessionId: Value<String?>(source.id),
            processedByUserId: Value<String?>(processedByUserId),
            createdAt: Value<DateTime>(whenUtc),
            updatedAt: Value<DateTime>(whenUtc),
          ),
        );
        movedLines++;
        movedTotal += snap.timeCostPiasters;
      }
      await db.operationsDao.updateSession(
        tenantId,
        source.id,
        SessionsCompanion(
          status: const Value<String>('transferred'),
          paymentStatus: const Value<String>('transferred'),
          endTimeUtc: Value<DateTime>(whenUtc),
          usedSeconds: Value<int>(snap.usedSeconds),
          timeCostPiasters: const Value<int>(0),
          ordersTotalPiasters: const Value<int>(0),
          totalPiasters: const Value<int>(0),
          destinationRef: Value<String>('lounge:$destId'),
          processedByUserId: Value<String?>(processedByUserId),
          version: Value<int>(source.version + 1),
          updatedAt: Value<DateTime>(whenUtc),
        ),
      );
    }

    for (final SessionOrderRow o in toMove) {
      await db.operationsDao.insertLoungeInvoiceItem(
        LoungeInvoiceItemsCompanion.insert(
          id: posting.newId(),
          tenantId: tenantId,
          loungeInvoiceId: destId,
          menuItemId: Value<String?>(o.menuItemId),
          itemNameSnapshot: o.itemNameSnapshot,
          unitPricePiasters: o.unitPricePiasters,
          qty: o.qty,
          totalPiasters: o.totalPiasters,
          modifiersJson: Value<String>(o.modifiersJson),
          originSessionId: Value<String?>(source.id),
          processedByUserId: Value<String?>(
            o.processedByUserId ?? processedByUserId,
          ),
          createdAt: Value<DateTime>(whenUtc),
          updatedAt: Value<DateTime>(whenUtc),
        ),
      );
      await db.operationsDao.softDeleteSessionOrder(tenantId, o.id, whenUtc);
      movedLines++;
      movedTotal += o.totalPiasters;
    }

    if (mode == RoomToLoungeMode.ordersOnly) {
      final int remOrders = await db.operationsDao.recomputeSessionOrdersTotal(
        tenantId,
        source.id,
      );
      await db.operationsDao.updateSession(
        tenantId,
        source.id,
        SessionsCompanion(
          ordersTotalPiasters: Value<int>(remOrders),
          totalPiasters: Value<int>(source.timeCostPiasters + remOrders),
          version: Value<int>(source.version + 1),
          updatedAt: Value<DateTime>(whenUtc),
        ),
      );
    }
    final int destTotal = await db.operationsDao.recomputeLoungeInvoiceTotal(
      tenantId,
      destId,
    );
    await db.operationsDao.updateLoungeInvoice(
      tenantId,
      destId,
      LoungeInvoicesCompanion(
        totalPiasters: Value<int>(destTotal),
        updatedAt: Value<DateTime>(whenUtc),
      ),
    );

    final String auditId = await posting.writeAuditLog(
      tenantId: tenantId,
      branchId: source.branchId,
      actorUserId: processedByUserId,
      action: mode == RoomToLoungeMode.fullSessionClose
          ? 'session_closed_to_lounge'
          : 'session_orders_transferred_to_lounge',
      entityType: 'session',
      entityId: source.id,
      summary:
          'ترحيل $movedLines بند من ${source.gamingDeviceName} إلى فاتورة صالة $destId',
      createdAtUtc: whenUtc,
    );

    result = TransferResult(
      sourceId: source.id,
      destinationId: destId,
      movedLineCount: movedLines,
      movedTotalPiasters: movedTotal,
      auditLogId: auditId,
    );
  });
  return result;
}
