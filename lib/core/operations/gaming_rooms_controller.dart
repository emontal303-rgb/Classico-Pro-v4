import 'package:classico_pro/core/accounting/accounting_exception.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/inventory/stock_check_service.dart';
import 'package:classico_pro/core/operations/gaming_rooms_models.dart';
import 'package:classico_pro/core/operations/gaming_rooms_mutations.dart';
import 'package:classico_pro/core/operations/operations_providers.dart';
import 'package:classico_pro/core/security/access_control_service.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/transfers/transfer_models.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

export 'package:classico_pro/core/operations/gaming_rooms_models.dart';

/// Shared Riverpod v3 controller for Desktop & Mobile gaming rooms screens.
class GamingRoomsController extends Notifier<GamingRoomsState> {
  static const Uuid _uuid = Uuid();

  @override
  GamingRoomsState build() => const GamingRoomsState();

  AppDatabase get _db => ref.read(appDatabaseProvider);
  StaffSession? get _staff => ref.read(activeStaffSessionProvider);

  void selectDevice(String deviceId) {
    state = state.copyWith(selectedDeviceId: deviceId, clearError: true);
  }

  Future<void> refresh() async {
    final StaffSession? staff = _staff;
    if (staff == null) return;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await ref
          .read(invoiceSettlementServiceProvider)
          .ensureDefaultPricingTypes(staff.tenantId);
      final List<DevicePricingTypeRow> pricingTypes = await _db.operationsDao
          .listPricingTypes(staff.tenantId);
      final List<GamingDeviceRow> devices =
          await (_db.select(_db.gamingDevices)
                ..where(
                  ($GamingDevicesTable t) =>
                      t.tenantId.equals(staff.tenantId) &
                      t.deletedAt.isNull() &
                      t.isActive.equals(true),
                )
                ..orderBy(<OrderingTerm Function($GamingDevicesTable)>[
                  ($GamingDevicesTable t) => OrderingTerm.asc(t.sortOrder),
                  ($GamingDevicesTable t) => OrderingTerm.asc(t.name),
                ]))
              .get();
      final List<SessionRow> runningSessions =
          await (_db.select(_db.sessions)..where(
                ($SessionsTable t) =>
                    t.tenantId.equals(staff.tenantId) &
                    t.status.equals('running') &
                    t.deletedAt.isNull(),
              ))
              .get();
      final Map<String, SessionRow> sessionByDevice = <String, SessionRow>{
        for (final SessionRow s in runningSessions) s.gamingDeviceId: s,
      };
      final List<GamingRoomVm> roomVms = <GamingRoomVm>[];
      for (final GamingDeviceRow d in devices) {
        final SessionRow? s = sessionByDevice[d.id];
        final List<SessionOrderRow> orders = s == null
            ? const <SessionOrderRow>[]
            : await _db.operationsDao.listSessionOrders(staff.tenantId, s.id);
        roomVms.add(GamingRoomVm(device: d, runningSession: s, orders: orders));
      }

      final List<MenuItemRow> menuItems =
          await (_db.select(_db.menuItems)
                ..where(
                  ($MenuItemsTable t) =>
                      t.tenantId.equals(staff.tenantId) &
                      t.deletedAt.isNull() &
                      t.isActive.equals(true),
                )
                ..orderBy(<OrderingTerm Function($MenuItemsTable)>[
                  ($MenuItemsTable t) => OrderingTerm.asc(t.name),
                ]))
              .get();
      final List<LoungeInvoiceRow> openLounge =
          await (_db.select(_db.loungeInvoices)
                ..where(
                  ($LoungeInvoicesTable t) =>
                      t.tenantId.equals(staff.tenantId) &
                      t.status.equals('open') &
                      t.deletedAt.isNull(),
                )
                ..orderBy(<OrderingTerm Function($LoungeInvoicesTable)>[
                  ($LoungeInvoicesTable t) => OrderingTerm.asc(t.createdAt),
                ]))
              .get();
      final List<CustomerRow> customers =
          await (_db.select(_db.customers)
                ..where(
                  ($CustomersTable t) =>
                      t.tenantId.equals(staff.tenantId) &
                      t.deletedAt.isNull() &
                      t.isArchived.equals(false),
                )
                ..orderBy(<OrderingTerm Function($CustomersTable)>[
                  ($CustomersTable t) => OrderingTerm.asc(t.name),
                ]))
              .get();

      ref
          .read(roomTickerHubProvider)
          .syncActiveDevices(
            runningSessions.map((SessionRow s) => s.gamingDeviceId),
          );

      if (!ref.mounted) return;
      final String? nextSelected =
          roomVms.any((GamingRoomVm r) => r.device.id == state.selectedDeviceId)
          ? state.selectedDeviceId
          : (roomVms.isNotEmpty ? roomVms.first.device.id : null);
      state = GamingRoomsState(
        isLoading: false,
        rooms: roomVms,
        pricingTypes: pricingTypes,
        selectedDeviceId: nextSelected,
        menuItems: menuItems,
        openLoungeInvoices: openLounge,
        customers: customers,
      );
    } on Exception catch (e) {
      if (ref.mounted) {
        state = state.copyWith(isLoading: false, errorMessage: '$e');
      }
    }
  }

  StaffSession _requireWritableStaff() {
    final StaffSession? staff = _staff;
    if (staff == null) {
      throw const AccountingException('UNAUTHENTICATED', 'يرجى تسجيل الدخول أولاً.');
    }
    if (ref.read(readOnlyBranchViewProvider)) {
      throw const AccountingException(
        'READ_ONLY_BRANCH',
        'النظام في وضع الاطلاع فقط أثناء استعراض فرع آخر.',
      );
    }
    if (!ref.read(accessControlProvider).canEdit('monitoring')) {
      throw const AccountingException(
        'FORBIDDEN',
        'ليست لديك صلاحية تعديل شاشة الأجهزة.',
      );
    }
    return staff;
  }

  Future<String> nextAutoName(String category) async {
    final String prefix = switch (category) {
      'playstation' => 'PlayStation',
      'billiard' => 'بلياردو',
      'ping_pong' => 'تنس طاولة',
      _ => 'جهاز',
    };
    final RegExp numTail = RegExp(r'(\d+)\s*$');
    int maxNum = 0;
    for (final GamingRoomVm r in state.rooms) {
      if (r.device.category != category) continue;
      final RegExpMatch? m = numTail.firstMatch(r.device.name);
      final int parsed = m == null ? 0 : (int.tryParse(m.group(1)!) ?? 0);
      if (parsed > maxNum) maxNum = parsed;
    }
    return '$prefix ${maxNum + 1}';
  }

  Future<void> addDevice({
    required String name,
    required String category,
    String? pricingTypeId,
    int? hourlyRatePiasters,
  }) async {
    final StaffSession? staff = _staff;
    if (staff == null) return;
    final String id = await GamingRoomsMutations.addDevice(
      db: _db,
      uuid: _uuid,
      staff: staff,
      name: name,
      category: category,
      pricingTypes: state.pricingTypes,
      sortOrder: state.rooms.length + 1,
      pricingTypeId: pricingTypeId,
      hourlyRatePiasters: hourlyRatePiasters,
    );
    await refresh();
    selectDevice(id);
  }

  Future<void> deleteIdleDevice(String deviceId) async {
    final StaffSession? staff = _staff;
    if (staff == null) return;
    await GamingRoomsMutations.deleteIdleDevice(
      db: _db,
      staff: staff,
      deviceId: deviceId,
    );
    await refresh();
  }

  Future<void> startSession({
    required String deviceId,
    required String? pricingTypeId,
    required int hourlyRatePiasters,
    int prepaidMinutes = 0,
  }) async {
    final StaffSession? staff = _staff;
    if (staff == null) return;
    final GamingRoomVm? room = state.rooms
        .where((GamingRoomVm r) => r.device.id == deviceId)
        .firstOrNull;
    if (room == null) return;
    final DevicePricingTypeRow? pt = pricingTypeId == null
        ? null
        : state.pricingTypes
              .where((DevicePricingTypeRow p) => p.id == pricingTypeId)
              .firstOrNull;
    await GamingRoomsMutations.startSession(
      db: _db,
      uuid: _uuid,
      staff: staff,
      device: room.device,
      alreadyRunning: room.isRunning,
      pricingType: pt,
      hourlyRatePiasters: hourlyRatePiasters,
      prepaidMinutes: prepaidMinutes,
    );
    await refresh();
  }

  Future<void> addOrder({
    required String sessionId,
    required MenuItemRow menuItem,
    required int qty,
  }) async {
    final StaffSession? staff = _staff;
    if (staff == null) return;
    final StockWarningReport warning = await StockCheckService.checkOrderItem(
      db: _db,
      tenantId: staff.tenantId,
      menuItem: menuItem,
      qty: qty,
    );
    await GamingRoomsMutations.addOrder(
      db: _db,
      uuid: _uuid,
      staff: staff,
      sessionId: sessionId,
      menuItem: menuItem,
      qty: qty,
    );
    if (warning.hasWarning && ref.mounted) {
      ref.read(toastProvider.notifier).warning(
        warning.toArabicMessage(),
        title: 'تنبيه مخزون',
      );
    }
    await refresh();
  }

  Future<void> removeOrder({
    required String sessionId,
    required String orderId,
  }) async {
    final StaffSession? staff = _staff;
    if (staff == null) return;
    await GamingRoomsMutations.removeOrder(
      db: _db,
      staff: staff,
      sessionId: sessionId,
      orderId: orderId,
    );
    await refresh();
  }

  Future<SettlementResult> settleSession({
    required String sessionId,
    required PaymentSplit split,
    String? customerId,
    bool overrideCreditLimit = false,
    DateTime? nowUtc,
  }) async {
    final StaffSession staff = _requireWritableStaff();
    final SettlementResult res = await ref
        .read(invoiceSettlementServiceProvider)
        .settleSession(
          tenantId: staff.tenantId,
          sessionId: sessionId,
          split: split,
          processedByUserId: staff.userId,
          customerId: customerId,
          overrideCreditLimit: overrideCreditLimit,
          nowUtc: nowUtc,
        );
    await refresh();
    return res;
  }

  Future<TransferResult> transferToDevice({
    required String sourceSessionId,
    required String targetDeviceId,
  }) async {
    final StaffSession staff = _requireWritableStaff();
    final TransferResult res = await ref
        .read(invoiceTransferServiceProvider)
        .transferSessionToSession(
          tenantId: staff.tenantId,
          sourceSessionId: sourceSessionId,
          targetDeviceId: targetDeviceId,
          processedByUserId: staff.userId,
        );
    await refresh();
    selectDevice(targetDeviceId);
    return res;
  }

  Future<TransferResult> transferToLounge({
    required String sourceSessionId,
    String? targetLoungeInvoiceId,
    String? newTableLabel,
    required RoomToLoungeMode mode,
  }) async {
    final StaffSession staff = _staff!;
    final TransferResult res = await ref
        .read(invoiceTransferServiceProvider)
        .transferSessionToLounge(
          tenantId: staff.tenantId,
          sourceSessionId: sourceSessionId,
          targetLoungeInvoiceId: targetLoungeInvoiceId,
          newTableLabel: newTableLabel,
          mode: mode,
          processedByUserId: staff.userId,
        );
    await refresh();
    return res;
  }

  Future<TransferResult> transferToCustomer({
    required String sessionId,
    required String customerId,
    bool overrideCreditLimit = false,
  }) async {
    final StaffSession staff = _staff!;
    final TransferResult res = await ref
        .read(invoiceTransferServiceProvider)
        .transferSessionToCustomer(
          tenantId: staff.tenantId,
          sessionId: sessionId,
          customerId: customerId,
          processedByUserId: staff.userId,
          overrideCreditLimit: overrideCreditLimit,
        );
    await refresh();
    return res;
  }
}

final NotifierProvider<GamingRoomsController, GamingRoomsState>
gamingRoomsProvider =
    NotifierProvider<GamingRoomsController, GamingRoomsState>(
      GamingRoomsController.new,
    );
