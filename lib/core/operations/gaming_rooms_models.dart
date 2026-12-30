import 'package:classico_pro/core/accounting/room_pricing_calculator.dart';
import 'package:classico_pro/core/database/app_database.dart';

/// Combined live view model for one gaming room / table row.
class GamingRoomVm {
  const GamingRoomVm({
    required this.device,
    this.runningSession,
    this.orders = const <SessionOrderRow>[],
  });

  final GamingDeviceRow device;
  final SessionRow? runningSession;
  final List<SessionOrderRow> orders;

  bool get isRunning => runningSession != null;

  int get ordersTotalPiasters {
    int sum = 0;
    for (final SessionOrderRow o in orders) {
      sum += o.totalPiasters;
    }
    return sum;
  }

  RoomTimeSnapshot snapshotAt(DateTime nowUtc) {
    final SessionRow? s = runningSession;
    if (s == null) {
      return const RoomTimeSnapshot(
        usedSeconds: 0,
        timeCostPiasters: 0,
        remainingSeconds: 0,
        isPrepaid: false,
        isPrepaidLowWarning: false,
        isPrepaidExpired: false,
        isLongSessionWarning: false,
      );
    }
    return RoomPricingCalculator.evaluate(
      startTimeUtc: s.startTimeUtc,
      nowUtc: nowUtc,
      hourlyRatePiasters: s.hourlyRatePiasters,
      prepaidSeconds: s.prepaidSeconds,
    );
  }
}

class GamingRoomsState {
  const GamingRoomsState({
    this.isLoading = false,
    this.rooms = const <GamingRoomVm>[],
    this.pricingTypes = const <DevicePricingTypeRow>[],
    this.selectedDeviceId,
    this.menuItems = const <MenuItemRow>[],
    this.openLoungeInvoices = const <LoungeInvoiceRow>[],
    this.customers = const <CustomerRow>[],
    this.errorMessage,
  });

  final bool isLoading;
  final List<GamingRoomVm> rooms;
  final List<DevicePricingTypeRow> pricingTypes;
  final String? selectedDeviceId;
  final List<MenuItemRow> menuItems;
  final List<LoungeInvoiceRow> openLoungeInvoices;
  final List<CustomerRow> customers;
  final String? errorMessage;

  GamingRoomVm? get selectedRoom {
    if (rooms.isEmpty) return null;
    if (selectedDeviceId == null) return rooms.first;
    for (final GamingRoomVm r in rooms) {
      if (r.device.id == selectedDeviceId) return r;
    }
    return rooms.first;
  }

  List<String> get existingNames =>
      rooms.map((GamingRoomVm r) => r.device.name).toList(growable: false);

  List<GamingRoomVm> get idleRooms =>
      rooms.where((GamingRoomVm r) => !r.isRunning).toList(growable: false);

  int get runningCount => rooms.where((GamingRoomVm r) => r.isRunning).length;

  GamingRoomsState copyWith({
    bool? isLoading,
    List<GamingRoomVm>? rooms,
    List<DevicePricingTypeRow>? pricingTypes,
    String? selectedDeviceId,
    List<MenuItemRow>? menuItems,
    List<LoungeInvoiceRow>? openLoungeInvoices,
    List<CustomerRow>? customers,
    String? errorMessage,
    bool clearError = false,
  }) {
    return GamingRoomsState(
      isLoading: isLoading ?? this.isLoading,
      rooms: rooms ?? this.rooms,
      pricingTypes: pricingTypes ?? this.pricingTypes,
      selectedDeviceId: selectedDeviceId ?? this.selectedDeviceId,
      menuItems: menuItems ?? this.menuItems,
      openLoungeInvoices: openLoungeInvoices ?? this.openLoungeInvoices,
      customers: customers ?? this.customers,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}
