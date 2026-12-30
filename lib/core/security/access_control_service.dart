import 'dart:convert';

import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/security/license_service.dart';
import 'package:classico_pro/core/security/rbac_catalog.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Unified access gate combining all 4 security layers (fail-closed defaults):
/// 1. License status (`trialActive`/`licensedActive`)
/// 2. Linked device RBAC (`inheritedRole` + `inheritedPermissionsJson`)
/// 3. Active staff user RBAC (wired on login in Sprint 5)
/// 4. System page visibility toggles & Multi-Branch Read-Only lock
class AccessControlService {
  const AccessControlService({
    required this.licenseAllowed,
    required this.isDeviceOwner,
    required this.devicePermissions,
    required this.staffIsAdmin,
    required this.staffPermissions,
    required this.hiddenSystemPages,
    required this.isReadOnlyBranchView,
  });

  final bool licenseAllowed;
  final bool isDeviceOwner;
  final Map<String, AccessLevel> devicePermissions;
  final bool staffIsAdmin;
  final Map<String, AccessLevel>? staffPermissions;
  final Set<String> hiddenSystemPages;
  final bool isReadOnlyBranchView;

  /// Evaluates effective access level for [moduleKey] using intersection
  /// (most restrictive wins — fail closed if staffPermissions is null and not admin).
  AccessLevel levelFor(String moduleKey) {
    if (!licenseAllowed) return AccessLevel.hidden;
    if (hiddenSystemPages.contains(moduleKey) &&
        RbacCatalog.toggleableVisibilityKeys.contains(moduleKey)) {
      return AccessLevel.hidden;
    }

    final AccessLevel deviceLevel = isDeviceOwner
        ? AccessLevel.full
        : (devicePermissions[moduleKey] ?? AccessLevel.hidden);

    final Map<String, AccessLevel>? staff = staffPermissions;
    final AccessLevel staffLevel = staffIsAdmin
        ? AccessLevel.full
        : (staff == null
              ? AccessLevel.hidden
              : (staff[moduleKey] ?? AccessLevel.hidden));

    final int minIndex = deviceLevel.index < staffLevel.index
        ? deviceLevel.index
        : staffLevel.index;
    final AccessLevel combined = AccessLevel.values[minIndex];

    if (isReadOnlyBranchView && combined == AccessLevel.full) {
      return AccessLevel.view;
    }
    return combined;
  }

  bool canView(String moduleKey) => levelFor(moduleKey) != AccessLevel.hidden;
  bool canEdit(String moduleKey) => levelFor(moduleKey) == AccessLevel.full;
  bool canDeleteOrVoid(String moduleKey) =>
      levelFor(moduleKey) == AccessLevel.full && staffIsAdmin;

  static AccessControlService evaluate({
    required LicenseState license,
    Map<String, AccessLevel>? staffPermissions,
    bool staffIsAdmin = false,
    Set<String> hiddenSystemPages = const <String>{},
    bool isReadOnlyBranchView = false,
  }) {
    if (license.isHydrating) {
      return AccessControlService(
        licenseAllowed: false,
        isDeviceOwner: false,
        devicePermissions: RbacCatalog.allHidden(),
        staffIsAdmin: false,
        staffPermissions: RbacCatalog.allHidden(),
        hiddenSystemPages: hiddenSystemPages,
        isReadOnlyBranchView: isReadOnlyBranchView,
      );
    }

    final bool isOwnerDevice = !license.isLinkedSubordinate;
    final Map<String, AccessLevel> devicePerms = isOwnerDevice
        ? RbacCatalog.allFull()
        : _decodeDevicePermissions(
            license.inheritedRole,
            license.inheritedPermissionsJson,
          );

    return AccessControlService(
      licenseAllowed: license.isAllowed,
      isDeviceOwner: isOwnerDevice,
      devicePermissions: devicePerms,
      staffIsAdmin: staffIsAdmin,
      staffPermissions: staffPermissions,
      hiddenSystemPages: hiddenSystemPages,
      isReadOnlyBranchView: isReadOnlyBranchView,
    );
  }

  /// Decodes device permissions fail-closed: corrupt JSON falls back to
  /// `allHidden()` (never elevates to cashier write access!). Explicit module
  /// JSON is honored even when `role == 'admin'`.
  static Map<String, AccessLevel> _decodeDevicePermissions(
    String? role,
    String? rawJson,
  ) {
    final String cleanRole = (role ?? 'viewer').toLowerCase().trim();
    if (rawJson != null && rawJson.trim().isNotEmpty) {
      try {
        final Object? decoded = jsonDecode(rawJson);
        if (decoded is Map<String, dynamic>) {
          final Object? mods = decoded['modules'];
          if (mods is Map && mods.isNotEmpty) {
            return RbacCatalog.parseLevels(decoded);
          }
        }
      } on FormatException {
        return RbacCatalog.allHidden();
      } on TypeError {
        return RbacCatalog.allHidden();
      }
    }
    if (cleanRole == 'owner' || cleanRole == 'admin') {
      return RbacCatalog.allFull();
    }
    return RbacCatalog.allHidden();
  }
}

/// System-wide hidden page toggles (updated by Settings -> System in Sprint 6).
class HiddenPagesController extends Notifier<Set<String>> {
  @override
  Set<String> build() => const <String>{};

  void setHidden(Set<String> keys) {
    state = keys.where(RbacCatalog.toggleableVisibilityKeys.contains).toSet();
  }
}

final NotifierProvider<HiddenPagesController, Set<String>>
hiddenSystemPagesProvider =
    NotifierProvider<HiddenPagesController, Set<String>>(
      HiddenPagesController.new,
    );

/// Tracks whether the operator is inspecting another branch in Read-Only mode.
class ReadOnlyBranchViewController extends Notifier<bool> {
  @override
  bool build() => false;

  void setReadOnly(bool value) => state = value;
}

final NotifierProvider<ReadOnlyBranchViewController, bool>
readOnlyBranchViewProvider =
    NotifierProvider<ReadOnlyBranchViewController, bool>(
      ReadOnlyBranchViewController.new,
    );

/// Fail-closed access gate wired to the logged-in staff user's real RBAC.
final Provider<AccessControlService> accessControlProvider =
    Provider<AccessControlService>((Ref ref) {
      final StaffSession? staff = ref.watch(activeStaffSessionProvider);
      return AccessControlService.evaluate(
        license: ref.watch(licenseProvider),
        staffIsAdmin: staff?.isAdmin ?? false,
        staffPermissions: staff?.permissions,
        hiddenSystemPages: ref.watch(hiddenSystemPagesProvider),
        isReadOnlyBranchView: ref.watch(readOnlyBranchViewProvider),
      );
    });
