import 'dart:convert';

import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/security/device_link_request_service.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/security/rbac_catalog.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SubscriptionAdminState {
  const SubscriptionAdminState({
    this.isLoading = false,
    this.linkedDevices = const <TenantDeviceRow>[],
    this.pendingRequests = const <IncomingLinkRequest>[],
    this.errorMessage,
    this.statusMessage,
  });

  final bool isLoading;
  final List<TenantDeviceRow> linkedDevices;
  final List<IncomingLinkRequest> pendingRequests;
  final String? errorMessage;
  final String? statusMessage;

  SubscriptionAdminState copyWith({
    bool? isLoading,
    List<TenantDeviceRow>? linkedDevices,
    List<IncomingLinkRequest>? pendingRequests,
    String? errorMessage,
    bool clearError = false,
    String? statusMessage,
    bool clearStatus = false,
  }) => SubscriptionAdminState(
    isLoading: isLoading ?? this.isLoading,
    linkedDevices: linkedDevices ?? this.linkedDevices,
    pendingRequests: pendingRequests ?? this.pendingRequests,
    errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    statusMessage: clearStatus ? null : (statusMessage ?? this.statusMessage),
  );
}

class SubscriptionAdminController extends Notifier<SubscriptionAdminState> {
  @override
  SubscriptionAdminState build() => const SubscriptionAdminState();

  AppDatabase get _db => ref.read(appDatabaseProvider);
  StaffSession? get _staff => ref.read(activeStaffSessionProvider);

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
      try {
        requests = await ref
            .read(deviceLinkRequestServiceProvider)
            .fetchIncomingRequests();
      } on Exception {
        // Offline / unconfigured cloud is normal in local POS mode.
      }

      if (!ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        linkedDevices: devices,
        pendingRequests: requests,
      );
    } on Exception catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'تعذر تحميل الأجهزة المرتبطة: $e',
      );
    }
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
