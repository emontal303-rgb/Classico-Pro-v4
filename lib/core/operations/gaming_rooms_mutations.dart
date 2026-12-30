import 'package:classico_pro/core/accounting/accounting_exception.dart';
import 'package:classico_pro/core/accounting/room_pricing_calculator.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

/// Pure Drift mutations for gaming devices, running sessions, and order lines.
abstract final class GamingRoomsMutations {
  static Future<String> addDevice({
    required AppDatabase db,
    required Uuid uuid,
    required StaffSession staff,
    required String name,
    required String category,
    required List<DevicePricingTypeRow> pricingTypes,
    required int sortOrder,
    String? pricingTypeId,
    int? hourlyRatePiasters,
  }) async {
    final String clean = name.trim();
    if (clean.isEmpty) {
      throw const AccountingException('EMPTY_NAME', 'أدخل اسم الجهاز أو الترابيزة.');
    }
    final DevicePricingTypeRow? pt = pricingTypeId != null
        ? pricingTypes
              .where((DevicePricingTypeRow p) => p.id == pricingTypeId)
              .firstOrNull
        : pricingTypes
              .where(
                (DevicePricingTypeRow p) =>
                    p.category ==
                    (category == 'playstation' ? 'playstation' : 'table'),
              )
              .firstOrNull;
    final DateTime nowUtc = DateTime.now().toUtc();
    final String id = uuid.v4();
    await db.operationsDao.insertGamingDevice(
      GamingDevicesCompanion.insert(
        id: id,
        tenantId: staff.tenantId,
        branchId: Value<String?>(staff.branchId.isEmpty ? null : staff.branchId),
        name: clean,
        category: Value<String>(category),
        pricingTypeId: Value<String?>(pt?.id),
        hourlyRatePiasters: Value<int>(
          hourlyRatePiasters ?? pt?.hourlyRatePiasters ?? 5000,
        ),
        sortOrder: Value<int>(sortOrder),
        createdAt: Value<DateTime>(nowUtc),
        updatedAt: Value<DateTime>(nowUtc),
      ),
    );
    return id;
  }

  static Future<void> deleteIdleDevice({
    required AppDatabase db,
    required StaffSession staff,
    required String deviceId,
  }) async {
    final SessionRow? running = await db.operationsDao.findRunningSessionOnDevice(
      staff.tenantId,
      deviceId,
    );
    if (running != null) {
      throw const AccountingException(
        'DEVICE_RUNNING',
        'لا يمكن حذف جهاز قيد التشغيل. قم بإيقافه ومحاسبته أولاً.',
      );
    }
    final DateTime nowUtc = DateTime.now().toUtc();
    await (db.update(db.gamingDevices)..where(
          ($GamingDevicesTable t) =>
              t.tenantId.equals(staff.tenantId) & t.id.equals(deviceId),
        ))
        .write(
          GamingDevicesCompanion(
            isActive: const Value<bool>(false),
            deletedAt: Value<DateTime>(nowUtc),
            updatedAt: Value<DateTime>(nowUtc),
          ),
        );
  }

  static Future<void> startSession({
    required AppDatabase db,
    required Uuid uuid,
    required StaffSession staff,
    required GamingDeviceRow device,
    required bool alreadyRunning,
    required DevicePricingTypeRow? pricingType,
    required int hourlyRatePiasters,
    required int prepaidMinutes,
  }) async {
    if (hourlyRatePiasters < 0) {
      throw const AccountingException(
        'INVALID_RATE',
        'سعر الساعة لا يمكن أن يكون سالباً.',
      );
    }
    if (alreadyRunning) {
      RoomPricingCalculator.assertCanModifyRateOrPrepaid('running');
    }
    final DateTime nowUtc = DateTime.now().toUtc();
    await db.transaction(() async {
      final SessionRow? live = await db.operationsDao.findRunningSessionOnDevice(
        staff.tenantId,
        device.id,
      );
      if (live != null) {
        throw const AccountingException(
          'DEVICE_ALREADY_RUNNING',
          'هذا الجهاز يعمل بالفعل في جلسة نشطة.',
        );
      }
      await (db.update(db.gamingDevices)..where(
            ($GamingDevicesTable t) =>
                t.tenantId.equals(staff.tenantId) & t.id.equals(device.id),
          ))
          .write(
            GamingDevicesCompanion(
              pricingTypeId: Value<String?>(pricingType?.id),
              hourlyRatePiasters: Value<int>(hourlyRatePiasters),
              updatedAt: Value<DateTime>(nowUtc),
            ),
          );
      await db.operationsDao.insertSession(
        SessionsCompanion.insert(
          id: uuid.v4(),
          tenantId: staff.tenantId,
          branchId: Value<String?>(staff.branchId.isEmpty ? null : staff.branchId),
          gamingDeviceId: device.id,
          gamingDeviceName: device.name,
          pricingTypeId: Value<String?>(pricingType?.id),
          pricingTypeName: Value<String>(pricingType?.name ?? ''),
          startTimeUtc: nowUtc,
          hourlyRatePiasters: hourlyRatePiasters,
          prepaidSeconds: Value<int>(prepaidMinutes > 0 ? prepaidMinutes * 60 : 0),
          processedByUserId: Value<String?>(staff.userId),
          createdAt: Value<DateTime>(nowUtc),
          updatedAt: Value<DateTime>(nowUtc),
        ),
      );
    });
  }

  static Future<void> addOrder({
    required AppDatabase db,
    required Uuid uuid,
    required StaffSession staff,
    required String sessionId,
    required MenuItemRow menuItem,
    required int qty,
  }) async {
    if (qty <= 0) return;
    final DateTime nowUtc = DateTime.now().toUtc();
    await db.transaction(() async {
      final SessionRow? session = await db.operationsDao.getSession(
        staff.tenantId,
        sessionId,
      );
      if (session == null || session.status != 'running' || session.deletedAt != null) {
        throw const AccountingException(
          'SESSION_NOT_RUNNING',
          'لا يمكن تعديل طلبات جلسة مغلقة أو غير نشطة.',
        );
      }
      await db.operationsDao.insertSessionOrder(
        SessionOrdersCompanion.insert(
          id: uuid.v4(),
          tenantId: staff.tenantId,
          sessionId: sessionId,
          menuItemId: Value<String?>(menuItem.id),
          itemNameSnapshot: menuItem.name,
          unitPricePiasters: menuItem.salePricePiasters,
          qty: qty,
          totalPiasters: menuItem.salePricePiasters * qty,
          processedByUserId: Value<String?>(staff.userId),
          createdAt: Value<DateTime>(nowUtc),
          updatedAt: Value<DateTime>(nowUtc),
        ),
      );
      final int ordersTotal = await db.operationsDao.recomputeSessionOrdersTotal(
        staff.tenantId,
        sessionId,
      );
      await db.operationsDao.updateSession(
        staff.tenantId,
        sessionId,
        SessionsCompanion(
          ordersTotalPiasters: Value<int>(ordersTotal),
          updatedAt: Value<DateTime>(nowUtc),
        ),
      );
    });
  }

  static Future<void> removeOrder({
    required AppDatabase db,
    required StaffSession staff,
    required String sessionId,
    required String orderId,
  }) async {
    final DateTime nowUtc = DateTime.now().toUtc();
    await db.transaction(() async {
      await db.operationsDao.softDeleteSessionOrder(
        staff.tenantId,
        orderId,
        nowUtc,
      );
      final int ordersTotal = await db.operationsDao.recomputeSessionOrdersTotal(
        staff.tenantId,
        sessionId,
      );
      await db.operationsDao.updateSession(
        staff.tenantId,
        sessionId,
        SessionsCompanion(
          ordersTotalPiasters: Value<int>(ordersTotal),
          updatedAt: Value<DateTime>(nowUtc),
        ),
      );
    });
  }
}
