import 'dart:convert';

import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/security/device_link_request_service.dart';
import 'package:classico_pro/core/security/device_session_auth_service.dart';
import 'package:classico_pro/core/security/hardware_id_service.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/security/license_service.dart';
import 'package:classico_pro/core/security/license_state_storage.dart';
import 'package:classico_pro/core/security/master_device_linking_client.dart';
import 'package:classico_pro/core/security/rbac_catalog.dart';
import 'package:classico_pro/core/security/secure_kv_store.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

export 'package:classico_pro/core/security/master_device_linking_client.dart';

class SubscriptionAdminState {
  const SubscriptionAdminState({
    this.isLoading = false,
    this.isBusy = false,
    this.linkedDevices = const <TenantDeviceRow>[],
    this.pendingRequests = const <IncomingLinkRequest>[],
    this.outgoingRequests = const <OutgoingLinkRequest>[],
    this.errorMessage,
    this.statusMessage,
  });

  final bool isLoading;
  final bool isBusy;
  final List<TenantDeviceRow> linkedDevices;
  final List<IncomingLinkRequest> pendingRequests;
  final List<OutgoingLinkRequest> outgoingRequests;
  final String? errorMessage;
  final String? statusMessage;

  SubscriptionAdminState copyWith({
    bool? isLoading,
    bool? isBusy,
    List<TenantDeviceRow>? linkedDevices,
    List<IncomingLinkRequest>? pendingRequests,
    List<OutgoingLinkRequest>? outgoingRequests,
    String? errorMessage,
    bool clearError = false,
    String? statusMessage,
    bool clearStatus = false,
  }) => SubscriptionAdminState(
    isLoading: isLoading ?? this.isLoading,
    isBusy: isBusy ?? this.isBusy,
    linkedDevices: linkedDevices ?? this.linkedDevices,
    pendingRequests: pendingRequests ?? this.pendingRequests,
    outgoingRequests: outgoingRequests ?? this.outgoingRequests,
    errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
  );
}

class SubscriptionAdminController extends Notifier<SubscriptionAdminState> {
  @override
  SubscriptionAdminState build() => const SubscriptionAdminState();

  AppDatabase get _db => ref.read(appDatabaseProvider);
  StaffSession? get _staff => ref.read(activeStaffSessionProvider);

  MasterDeviceLinkingClient get _masterClient => MasterDeviceLinkingClient(
    authService: ref.read(deviceSessionAuthProvider),
    storage: LicenseStateStorage(ref.read(secureKvStoreProvider)),
  );

  Future<void> refresh() async {
    final StaffSession? session = _staff;
    if (session == null) return;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final List<TenantDeviceRow> devices =
          await (_db.select(_db.tenantDevices)
                ..where(
                  ($TenantDevicesTable t) =>
                      t.tenantId.equals(session.tenantId) & t.deletedAt.isNull(),
                )
                ..orderBy(<OrderingTerm Function($TenantDevicesTable)>[
                  ($TenantDevicesTable t) => OrderingTerm.desc(t.isMaster),
                  ($TenantDevicesTable t) => OrderingTerm.asc(t.deviceLabel),
                ]))
              .get();

      List<IncomingLinkRequest> requests = const <IncomingLinkRequest>[];
      List<OutgoingLinkRequest> outgoing = const <OutgoingLinkRequest>[];
      try {
        requests = await ref
            .read(deviceLinkRequestServiceProvider)
            .fetchIncomingRequests();
      } on Exception {
        // Offline / unconfigured cloud is normal in local POS mode.
      }
      try {
        outgoing = await _masterClient.fetchOutgoingPending(
          license: ref.read(licenseProvider),
        );
      } on Object {
        // Ignore when offline or not a master device.
      }

      if (!ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        linkedDevices: devices,
        pendingRequests: requests,
        outgoingRequests: outgoing,
      );
    } on Exception catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'تعذر تحميل الأجهزة المرتبطة: $e',
      );
    }
  }

  /// Sends a consent-based link request from the Master device to an employee
  /// device serial (`CP-AND-...` / `CP-WIN-...`), optionally using custom
  /// [permissionsOverride] that match the linked employee's RBAC matrix.
  Future<String?> sendLinkRequest({
    required String targetSerial,
    required String employeeName,
    required String platform,
    required String role,
    Map<String, AccessLevel>? permissionsOverride,
  }) async {
    final StaffSession? session = _staff;
    final LicenseState license = ref.read(licenseProvider);
    if (session == null || !session.isAdmin || license.isLinkedSubordinate) {
      return 'ربط الأجهزة متاح للمدير من الجهاز الرئيسي فقط.';
    }
    final String cleanSerial = HardwareIdService.normalize(targetSerial);
    if (cleanSerial.length < 8) return 'أدخل سيريال جهاز صحيح.';
    if (employeeName.trim().isEmpty) return 'أدخل اسم الموظف أو الجهاز.';
    if (cleanSerial == HardwareIdService.normalize(license.deviceSerial)) {
      return 'لا يمكن ربط الجهاز بنفسه.';
    }
    if (state.linkedDevices.length >= license.maxDevices) {
      return 'تم الوصول للحد الأقصى للأجهزة (${license.maxDevices}).';
    }
    state = state.copyWith(isBusy: true);
    try {
      final Map<String, AccessLevel> effectivePerms = permissionsOverride ??
          switch (role) {
            'admin' || 'manager' => RbacCatalog.allFull(),
            'cashier' || 'waiter' => RbacCatalog.cashierPreset(),
            _ => <String, AccessLevel>{
                for (final RbacModuleDef m in RbacCatalog.modules)
                  m.key: AccessLevel.view,
              },
          };
      await _masterClient.createLinkRequest(
        license: license,
        targetSerial: cleanSerial,
        employeeName: employeeName.trim(),
        platform: platform,
        role: role,
        permissionsPayload: RbacCatalog.toPermissionsPayload(effectivePerms),
      );
      await refresh();
      return null;
    } on Object catch (e) {
      return e.toString().replaceFirst('Bad state: ', '');
    } finally {
      if (ref.mounted) state = state.copyWith(isBusy: false);
    }
  }

  Future<String?> cancelOutgoingRequest(String requestId) async {
    try {
      await _masterClient.cancelLinkRequest(
        license: ref.read(licenseProvider),
        requestId: requestId,
      );
      await refresh();
      return null;
    } on Object catch (e) {
      return e.toString().replaceFirst('Bad state: ', '');
    }
  }

  Future<String?> revokeDevice(TenantDeviceRow device) async {
    final StaffSession? session = _staff;
    if (session == null || !session.isAdmin) return 'الإجراء متاح للمدير فقط.';
    if (device.isMaster) return 'لا يمكن إلغاء ربط الجهاز الرئيسي.';
    try {
      await _masterClient.revokeLinkedDevice(
        license: ref.read(licenseProvider),
        employeeSerial: device.deviceSerial,
      );
    } on Object {
      // Proceed to local soft-delete so offline unlink still works cleanly.
    }
    final DateTime now = DateTime.now().toUtc();
    await (_db.update(_db.tenantDevices)
          ..where(($TenantDevicesTable t) => t.id.equals(device.id)))
        .write(
      TenantDevicesCompanion(
        isActive: const Value<bool>(false),
        deletedAt: Value<DateTime>(now),
        updatedAt: Value<DateTime>(now),
      ),
    );
    await refresh();
    return null;
  }

  Future<String?> updateDevicePermissions(
    String deviceId,
    Map<String, AccessLevel> permissions,
  ) async {
    final StaffSession? session = _staff;
    if (session == null || !session.isAdmin) {
      return 'تعديل صلاحيات الأجهزة متاح للمدير فقط.';
    }
    await (_db.update(_db.tenantDevices)
          ..where(($TenantDevicesTable t) => t.id.equals(deviceId)))
        .write(
      TenantDevicesCompanion(
        permissionsJson: Value<String>(
          jsonEncode(RbacCatalog.toPermissionsPayload(permissions)),
        ),
        updatedAt: Value<DateTime>(DateTime.now().toUtc()),
      ),
    );
    await refresh();
    return null;
  }

  Future<String?> toggleDeviceActive(TenantDeviceRow device, bool active) async {
    final StaffSession? session = _staff;
    if (session == null || !session.isAdmin) {
      return 'الإجراء متاح للمدير فقط.';
    }
    if (device.isMaster) return 'لا يمكن تعطيل الجهاز الرئيسي.';
    await (_db.update(_db.tenantDevices)
          ..where(($TenantDevicesTable t) => t.id.equals(device.id)))
        .write(
      TenantDevicesCompanion(
        isActive: Value<bool>(active),
        updatedAt: Value<DateTime>(DateTime.now().toUtc()),
      ),
    );
    await refresh();
    return null;
  }
}

final NotifierProvider<SubscriptionAdminController, SubscriptionAdminState>
subscriptionAdminProvider =
    NotifierProvider<SubscriptionAdminController, SubscriptionAdminState>(
      SubscriptionAdminController.new,
    );
