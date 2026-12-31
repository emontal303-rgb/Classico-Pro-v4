import 'package:classico_pro/core/accounting/room_pricing_calculator.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/operations/default_menu_seed.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

/// Seeds starter gaming rooms & tables on First-Run local setup.
Future<void> seedStarterGamingDevices({
  required AppDatabase db,
  required Uuid uuid,
  required String tenantId,
  required String branchId,
  required DateTime nowUtc,
}) async {
  final List<DevicePricingTypeRow> types = await db.operationsDao
      .listPricingTypes(tenantId);
  DevicePricingTypeRow? byName(String name) =>
      types.where((DevicePricingTypeRow p) => p.name == name).firstOrNull;

  final List<({String name, String cat, DevicePricingTypeRow? pt, int order})>
  starters = <({String name, String cat, DevicePricingTypeRow? pt, int order})>[
    (name: 'PlayStation 1', cat: 'playstation', pt: byName('PS5 Single'), order: 1),
    (name: 'PlayStation 2', cat: 'playstation', pt: byName('PS5 Single'), order: 2),
    (name: 'PlayStation 3', cat: 'playstation', pt: byName('PS4 Single'), order: 3),
    (name: 'PlayStation 4', cat: 'playstation', pt: byName('PS4 Single'), order: 4),
    (name: 'بلياردو 1', cat: 'billiard', pt: byName('بلياردو'), order: 5),
    (name: 'تنس طاولة 1', cat: 'ping_pong', pt: byName('تنس طاولة'), order: 6),
  ];

  final int fallbackRate =
      RoomPricingCalculator.defaultPricingTypes.first.hourlyRatePiasters;
  for (final s in starters) {
    await db.operationsDao.insertGamingDevice(
      GamingDevicesCompanion.insert(
        id: uuid.v4(),
        tenantId: tenantId,
        branchId: Value<String?>(branchId),
        name: s.name,
        category: Value<String>(s.cat),
        pricingTypeId: Value<String?>(s.pt?.id),
        hourlyRatePiasters: Value<int>(s.pt?.hourlyRatePiasters ?? fallbackRate),
        sortOrder: Value<int>(s.order),
        createdAt: Value<DateTime>(nowUtc),
        updatedAt: Value<DateTime>(nowUtc),
      ),
    );
  }
  await seedDefaultMenuItemsIfEmpty(
    db: db,
    uuid: uuid,
    tenantId: tenantId,
    nowUtc: nowUtc,
  );
}
