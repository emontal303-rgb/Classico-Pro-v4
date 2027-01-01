import 'dart:convert';

import 'package:classico_pro/core/security/access_control_service.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/security/rbac_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('RbacCatalog includes archive_tournaments and all 7 archive + 9 settings tabs', () {
    expect(RbacCatalog.allKeys, contains('archive_tournaments'));
    expect(RbacCatalog.childrenOf('archive').length, 7);
    expect(RbacCatalog.childrenOf('settings').length, 9);
    expect(RbacCatalog.toggleableVisibilityKeys.length, 8);
    expect(RbacCatalog.toggleableVisibilityKeys, contains('home'));
  });

  test('RbacCatalog.applyCascade enforces parent-child constraints', () {
    Map<String, AccessLevel> map = RbacCatalog.allFull();
    map = RbacCatalog.applyCascade(map, 'archive', AccessLevel.hidden);
    expect(map['archive_tournaments'], AccessLevel.hidden);
    expect(map['archive_global'], AccessLevel.hidden);

    map = RbacCatalog.applyCascade(map, 'archive_tournaments', AccessLevel.full);
    expect(map['archive'], AccessLevel.view);
    expect(map['archive_tournaments'], AccessLevel.full);

    map = RbacCatalog.applyCascade(map, 'archive', AccessLevel.view);
    expect(map['archive_tournaments'], AccessLevel.view);

    final Map<String, dynamic> payload = RbacCatalog.toPermissionsPayload(map);
    final Map<String, AccessLevel> decoded = RbacCatalog.parseLevels(payload);
    expect(decoded['archive_tournaments'], AccessLevel.view);
    expect(decoded['monitoring'], AccessLevel.full);
  });

  test('AccessControlService enforces intersection, license lock, visibility & read-only branch', () {
    const LicenseState hydrating = LicenseState(
      status: LicenseStatus.trialActive,
      deviceSerial: '...',
      isHydrating: true,
    );
    expect(AccessControlService.evaluate(license: hydrating).canView('monitoring'), isFalse);

    const LicenseState expired = LicenseState(
      status: LicenseStatus.expired,
      deviceSerial: 'CP-WIN-1111-2222-3333-4444',
    );
    expect(AccessControlService.evaluate(license: expired).canView('monitoring'), isFalse);

    final Map<String, AccessLevel> cashier = RbacCatalog.cashierPreset();
    final LicenseState linked = LicenseState(
      status: LicenseStatus.licensedActive,
      deviceSerial: 'CP-AND-AAAA-BBBB-CCCC-DDDD',
      inheritedMasterSerial: 'CP-WIN-1111-2222-3333-4444',
      inheritedRole: 'cashier',
      inheritedPermissionsJson: jsonEncode(
        RbacCatalog.toPermissionsPayload(cashier),
      ),
    );
    final AccessControlService acs = AccessControlService.evaluate(
      license: linked,
      staffIsAdmin: true,
      hiddenSystemPages: const <String>{'gamepad'},
      isReadOnlyBranchView: true,
    );

    expect(acs.canView('monitoring'), isTrue);
    expect(acs.canEdit('monitoring'), isFalse); // Read-only branch downgrade!
    expect(acs.canView('gamepad'), isFalse); // System toggle!
    expect(acs.canView('settings_staff'), isFalse); // Linked cashier restriction!
  });

  test('AccessControlService fails closed on corrupt JSON, defaults non-admin, and honors explicit admin restrictions', () {
    const LicenseState master = LicenseState(
      status: LicenseStatus.licensedActive,
      deviceSerial: 'CP-WIN-1111-2222-3333-4444',
    );
    // Default staffIsAdmin is false (fail-closed).
    expect(
      AccessControlService.evaluate(license: master).canView('settings_staff'),
      isFalse,
    );
    // Explicit linked admin still honors module JSON restrictions.
    final LicenseState restrictedLinkedAdmin = LicenseState(
      status: LicenseStatus.licensedActive,
      deviceSerial: 'CP-AND-AAAA-BBBB-CCCC-0001',
      inheritedMasterSerial: 'CP-WIN-1111-2222-3333-4444',
      inheritedRole: 'admin',
      inheritedPermissionsJson: jsonEncode(
        RbacCatalog.toPermissionsPayload(
          RbacCatalog.applyCascade(
            RbacCatalog.allFull(),
            'settings_reports',
            AccessLevel.hidden,
          ),
        ),
      ),
    );
    final AccessControlService restrictedAdmin = AccessControlService.evaluate(
      license: restrictedLinkedAdmin,
      staffIsAdmin: true,
    );
    expect(restrictedAdmin.canView('monitoring'), isTrue);
    expect(restrictedAdmin.canView('settings_reports'), isFalse);

    // Non-admin staff member honors explicit staffPermissions intersection.
    final AccessControlService staffScoped = AccessControlService.evaluate(
      license: master,
      staffPermissions: RbacCatalog.cashierPreset(),
    );
    expect(staffScoped.canView('monitoring'), isTrue);
    expect(staffScoped.canView('settings_staff'), isFalse);

    // Corrupt linked JSON fails closed to allHidden().
    const LicenseState corruptLinked = LicenseState(
      status: LicenseStatus.licensedActive,
      deviceSerial: 'CP-AND-AAAA-BBBB-CCCC-DDDD',
      inheritedMasterSerial: 'CP-WIN-1111-2222-3333-4444',
      inheritedRole: 'admin',
      inheritedPermissionsJson: '{broken-json',
    );
    expect(
      AccessControlService.evaluate(
        license: corruptLinked,
        staffIsAdmin: true,
      ).canView('monitoring'),
      isFalse,
    );
  });
}
