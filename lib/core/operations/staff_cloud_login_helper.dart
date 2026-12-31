import 'dart:convert';

import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/security/auth_lock_controller.dart';
import 'package:classico_pro/core/security/device_session_auth_service.dart';
import 'package:classico_pro/core/security/rbac_catalog.dart';
import 'package:classico_pro/core/security/staff_cloud_verifier.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:drift/drift.dart';

/// Online fallback for linked devices: verifies employee password/PIN against
/// Edge Function `device-verify-staff` and caches a local PBKDF2 verifier in
/// SQLite so subsequent logins on that phone work 100% offline as well.
abstract final class StaffCloudLoginHelper {
  static Future<UserRow?> verifyPasswordAndCache({
    required AppDatabase db,
    required DeviceSessionAuthService sessionAuth,
    required String username,
    required String password,
  }) async {
    final VerifiedCloudStaff? remote = await StaffCloudVerifier.verifyPassword(
      sessionAuth: sessionAuth,
      username: username,
      password: password,
    );
    if (remote == null) return null;
    final String pwHash = await SecretHasher.hashSecret(password);
    return _upsertLocalUser(db: db, staff: remote, passwordHash: pwHash);
  }

  static Future<UserRow?> verifyPinAndCache({
    required AppDatabase db,
    required DeviceSessionAuthService sessionAuth,
    required String pin,
  }) async {
    final VerifiedCloudStaff? remote = await StaffCloudVerifier.verifyPin(
      sessionAuth: sessionAuth,
      pin: pin,
    );
    if (remote == null) return null;
    final String pinHash = await SecretHasher.hashSecret(pin);
    return _upsertLocalUser(db: db, staff: remote, pinHash: pinHash);
  }

  static Future<UserRow> _upsertLocalUser({
    required AppDatabase db,
    required VerifiedCloudStaff staff,
    String? passwordHash,
    String? pinHash,
  }) async {
    final DateTime now = DateTime.now().toUtc();
    final UserRow? existing =
        await (db.select(db.users)
              ..where(($UsersTable t) => t.id.equals(staff.id))
              ..limit(1))
            .getSingleOrNull();
    final String permsJson = jsonEncode(staff.permissionsJson);

    if (existing == null) {
      await db
          .into(db.users)
          .insert(
            UsersCompanion.insert(
              id: staff.id,
              tenantId: staff.tenantId,
              branchId: Value<String?>(staff.branchId),
              username: staff.username.trim().toLowerCase(),
              displayName: Value<String>(staff.displayName),
              role: Value<String>(staff.role),
              passwordHash:
                  passwordHash ?? '!cloud_remote_no_local_password!',
              pinHash: Value<String?>(pinHash),
              permissionsJson: Value<String>(permsJson),
              isActive: const Value<bool>(true),
              isProtectedAdmin: Value<bool>(staff.isProtectedAdmin),
              createdAt: Value<DateTime>(now),
              updatedAt: Value<DateTime>(now),
            ),
          );
    } else {
      await (db.update(db.users)
            ..where(($UsersTable t) => t.id.equals(staff.id)))
          .write(
            UsersCompanion(
              displayName: Value<String>(staff.displayName),
              role: Value<String>(staff.role),
              branchId: Value<String?>(staff.branchId),
              permissionsJson: Value<String>(permsJson),
              isActive: const Value<bool>(true),
              passwordHash: passwordHash != null
                  ? Value<String>(passwordHash)
                  : const Value<String>.absent(),
              pinHash: pinHash != null
                  ? Value<String?>(pinHash)
                  : const Value<String?>.absent(),
              updatedAt: Value<DateTime>(now),
            ),
          );
    }

    return (db.select(db.users)
          ..where(($UsersTable t) => t.id.equals(staff.id))
          ..limit(1))
        .getSingle();
  }

  /// Hydrates a `StaffSession` (tenant business name, branch fallback, and RBAC).
  static Future<StaffSession> toStaffSession({
    required AppDatabase db,
    required UserRow user,
    required String fallbackBusinessName,
  }) async {
    final TenantRow? tenant = await (db.select(
      db.tenants,
    )..where(($TenantsTable t) => t.id.equals(user.tenantId))).getSingleOrNull();
    String branchId = user.branchId ?? '';
    if (branchId.isEmpty) {
      final BranchRow? mainBranch =
          await (db.select(db.branches)
                ..where(
                  ($BranchesTable t) =>
                      t.tenantId.equals(user.tenantId) & t.deletedAt.isNull(),
                )
                ..limit(1))
              .getSingleOrNull();
      branchId = mainBranch?.id ?? '';
    }
    Map<String, AccessLevel>? parsedPerms;
    if (user.role == 'admin' || user.isProtectedAdmin) {
      parsedPerms = RbacCatalog.allFull();
    } else if (user.permissionsJson.trim().isNotEmpty) {
      try {
        final Object? decoded = jsonDecode(user.permissionsJson);
        if (decoded is Map<String, dynamic>) {
          parsedPerms = RbacCatalog.parseLevels(decoded);
        }
      } on FormatException {
        parsedPerms = RbacCatalog.allHidden();
      }
    }
    return StaffSession(
      userId: user.id,
      tenantId: user.tenantId,
      branchId: branchId,
      username: user.username,
      displayName: user.displayName,
      role: user.role,
      isProtectedAdmin: user.isProtectedAdmin,
      businessName: tenant?.businessName ?? fallbackBusinessName,
      permissions: parsedPerms,
      hasPin: user.pinHash != null && user.pinHash!.isNotEmpty,
    );
  }
}
