import 'dart:convert';

import 'package:classico_pro/core/accounting/posting_service.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/inventory/inventory_bom_service.dart';
import 'package:classico_pro/core/operations/auth_models.dart';
import 'package:classico_pro/core/operations/auth_seed_helper.dart';
import 'package:classico_pro/core/security/auth_lock_controller.dart';
import 'package:classico_pro/core/security/license_service.dart';
import 'package:classico_pro/core/security/rbac_catalog.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/transfers/invoice_settlement_service.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

export 'package:classico_pro/core/operations/auth_models.dart';

/// Manages First-Run local setup, PBKDF2 password login, and quick cashier
/// PIN switch without any hardcoded credentials or auto-login bypasses.
class AuthController extends Notifier<AuthGateState> {
  static const Uuid _uuid = Uuid();
  int _pinFailures = 0;
  DateTime? _pinLockedUntilUtc;

  @override
  AuthGateState build() => const AuthGateState();

  AppDatabase get _db => ref.read(appDatabaseProvider);

  Future<void> hydrate() async {
    state = state.copyWith(isHydrating: true, clearError: true);
    try {
      final List<TenantRow> tenants = await (_db.select(
        _db.tenants,
      )..where(($TenantsTable t) => t.deletedAt.isNull())).get();
      final List<UserRow> users =
          await (_db.select(_db.users)
                ..where(
                  ($UsersTable t) =>
                      t.deletedAt.isNull() & t.isActive.equals(true),
                )
                ..orderBy(<OrderingTerm Function($UsersTable)>[
                  ($UsersTable t) => OrderingTerm.desc(t.isProtectedAdmin),
                  ($UsersTable t) => OrderingTerm.asc(t.username),
                ]))
              .get();

      if (!ref.mounted) return;
      if (tenants.isEmpty || users.isEmpty) {
        state = AuthGateState(
          isHydrating: false,
          needsSetup: true,
          businessName: tenants.isNotEmpty
              ? tenants.first.businessName
              : ref.read(licenseProvider).businessName,
        );
        return;
      }

      state = AuthGateState(
        isHydrating: false,
        needsSetup: false,
        businessName: tenants.first.businessName,
        staffOptions: users
            .map(
              (UserRow u) => StaffLoginOption(
                id: u.id,
                username: u.username,
                displayName: u.displayName,
                role: u.role,
                hasPin: u.pinHash != null && u.pinHash!.isNotEmpty,
              ),
            )
            .toList(growable: false),
      );
    } on Exception catch (e) {
      if (!ref.mounted) return;
      state = AuthGateState(
        isHydrating: false,
        needsSetup: true,
        errorMessage: 'تعذر قراءة بيانات الدخول المحلية: $e',
      );
    }
  }

  Future<bool> completeFirstRunSetup({
    required String businessName,
    required String adminDisplayName,
    required String username,
    required String password,
    String pin = '',
    bool seedStarterDevices = true,
  }) async {
    final String cleanBiz = businessName.trim().isEmpty
        ? 'Classico Pro'
        : businessName.trim();
    final String cleanUser = username.trim().toLowerCase();
    final String cleanDisplay = adminDisplayName.trim().isEmpty
        ? 'المدير العام'
        : adminDisplayName.trim();
    if (cleanUser.length < 3) {
      state = state.copyWith(errorMessage: 'اسم المستخدم يجب أن يكون 3 أحرف على الأقل.');
      return false;
    }
    if (password.length < 4) {
      state = state.copyWith(errorMessage: 'كلمة المرور يجب أن تكون 4 أحرف على الأقل.');
      return false;
    }
    final String cleanPin = pin.trim();
    if (cleanPin.isNotEmpty && !RegExp(r'^\d{4,6}$').hasMatch(cleanPin)) {
      state = state.copyWith(errorMessage: 'رمز PIN السريع يجب أن يكون 4 إلى 6 أرقام.');
      return false;
    }

    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final String passwordHash = await SecretHasher.hashSecret(password);
      final String? pinHash = cleanPin.isNotEmpty
          ? await SecretHasher.hashSecret(cleanPin)
          : null;
      final DateTime nowUtc = DateTime.now().toUtc();
      final String serial = ref.read(licenseProvider).deviceSerial;
      final TenantRow? existingTenant = await (_db.select(
        _db.tenants,
      )..where(($TenantsTable t) => t.deletedAt.isNull())..limit(1)).getSingleOrNull();
      final String effectiveTenantId =
          existingTenant?.id ?? ref.read(licenseProvider).inheritedTenantId ?? _uuid.v4();
      final BranchRow? existingMain = await (_db.select(_db.branches)
            ..where(
              ($BranchesTable t) =>
                  t.tenantId.equals(effectiveTenantId) & t.deletedAt.isNull(),
            )
            ..limit(1))
          .getSingleOrNull();
      final String effectiveBranchId = existingMain?.id ?? _uuid.v4();
      final String userId = _uuid.v4();

      final PostingService posting = PostingService(_db);
      final InvoiceSettlementService settlement = InvoiceSettlementService(
        db: _db,
        posting: posting,
        inventory: InventoryBomService(_db, posting),
      );

      await _db.transaction(() async {
        if (existingTenant == null) {
          await _db.into(_db.tenants).insert(
            TenantsCompanion.insert(
              id: effectiveTenantId,
              businessName: Value<String>(cleanBiz),
              masterDeviceSerial: serial.isEmpty ? 'LOCAL-$effectiveTenantId' : serial,
              createdAt: Value<DateTime>(nowUtc),
              updatedAt: Value<DateTime>(nowUtc),
            ),
          );
        }
        if (existingMain == null) {
          await _db.into(_db.branches).insert(
            BranchesCompanion.insert(
              id: effectiveBranchId,
              tenantId: effectiveTenantId,
              name: 'الفرع الرئيسي',
              code: const Value<String>('MAIN'),
              isMain: const Value<bool>(true),
              createdAt: Value<DateTime>(nowUtc),
              updatedAt: Value<DateTime>(nowUtc),
            ),
          );
        }
        await _db.into(_db.users).insert(
          UsersCompanion.insert(
            id: userId,
            tenantId: effectiveTenantId,
            branchId: Value<String?>(effectiveBranchId),
            username: cleanUser,
            displayName: Value<String>(cleanDisplay),
            passwordHash: passwordHash,
            pinHash: Value<String?>(pinHash),
            role: const Value<String>('admin'),
            permissionsJson: Value<String>(
              jsonEncode(RbacCatalog.toPermissionsPayload(RbacCatalog.allFull())),
            ),
            isProtectedAdmin: const Value<bool>(true),
            joinedAt: Value<DateTime>(nowUtc),
            createdAt: Value<DateTime>(nowUtc),
            updatedAt: Value<DateTime>(nowUtc),
          ),
        );
        await posting.ensureDefaultAccounts(effectiveTenantId);
        await settlement.ensureDefaultPricingTypes(effectiveTenantId);
        if (seedStarterDevices) {
          await seedStarterGamingDevices(
            db: _db,
            uuid: _uuid,
            tenantId: effectiveTenantId,
            branchId: effectiveBranchId,
            nowUtc: nowUtc,
          );
        }
      });

      ref.read(activeStaffSessionProvider.notifier).setSession(
        StaffSession(
          userId: userId,
          tenantId: effectiveTenantId,
          branchId: effectiveBranchId,
          username: cleanUser,
          displayName: cleanDisplay,
          role: 'admin',
          isProtectedAdmin: true,
          businessName: cleanBiz,
          permissions: RbacCatalog.allFull(),
          hasPin: pinHash != null,
        ),
      );
      await hydrate();
      return true;
    } on Exception catch (e) {
      if (ref.mounted) {
        state = state.copyWith(isBusy: false, errorMessage: 'فشل إنشاء الحساب: $e');
      }
      return false;
    }
  }

  Future<bool> loginWithPassword({
    required String username,
    required String password,
  }) async {
    final String cleanUser = username.trim().toLowerCase();
    if (cleanUser.isEmpty || password.isEmpty) {
      state = state.copyWith(errorMessage: 'أدخل اسم المستخدم وكلمة المرور.');
      return false;
    }
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final UserRow? user =
          await (_db.select(_db.users)
                ..where(
                  ($UsersTable t) =>
                      t.username.equals(cleanUser) &
                      t.isActive.equals(true) &
                      t.deletedAt.isNull(),
                )
                ..limit(1))
              .getSingleOrNull();
      if (user == null ||
          !await SecretHasher.verifySecret(password, user.passwordHash)) {
        if (ref.mounted) {
          state = state.copyWith(
            isBusy: false,
            errorMessage: 'اسم المستخدم أو كلمة المرور غير صحيحة.',
          );
        }
        return false;
      }
      final StaffSession session = await _toStaffSession(user);
      ref.read(activeStaffSessionProvider.notifier).setSession(session);
      if (ref.mounted) state = state.copyWith(isBusy: false, clearError: true);
      return true;
    } on Exception catch (e) {
      if (ref.mounted) {
        state = state.copyWith(isBusy: false, errorMessage: 'تعذر تسجيل الدخول: $e');
      }
      return false;
    }
  }

  Future<bool> switchWithPin(String pin) async {
    final String cleanPin = pin.trim();
    if (!RegExp(r'^\d{4,6}$').hasMatch(cleanPin)) {
      state = state.copyWith(errorMessage: 'رمز PIN يجب أن يتكون من 4 إلى 6 أرقام.');
      return false;
    }
    final DateTime nowUtc = DateTime.now().toUtc();
    if (_pinLockedUntilUtc != null && nowUtc.isBefore(_pinLockedUntilUtc!)) {
      final int secs = _pinLockedUntilUtc!.difference(nowUtc).inSeconds + 1;
      state = state.copyWith(
        errorMessage: 'تم إيقاف محاولات PIN مؤقتاً ($secs ثانية) لحماية الحساب.',
      );
      return false;
    }
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final List<UserRow> candidates =
          await (_db.select(_db.users)..where(
                ($UsersTable t) =>
                    t.pinHash.isNotNull() &
                    t.isActive.equals(true) &
                    t.deletedAt.isNull(),
              ))
              .get();
      UserRow? matched;
      for (final UserRow user in candidates) {
        if (user.pinHash != null &&
            await SecretHasher.verifySecret(cleanPin, user.pinHash!)) {
          matched = user;
          break;
        }
      }
      if (matched == null) {
        _pinFailures++;
        if (_pinFailures >= 5) {
          _pinLockedUntilUtc = DateTime.now().toUtc().add(
            const Duration(seconds: 30),
          );
          _pinFailures = 0;
        }
        if (ref.mounted) {
          state = state.copyWith(
            isBusy: false,
            errorMessage: 'رمز PIN غير مطابق لأي موظف نشط.',
          );
        }
        return false;
      }
      _pinFailures = 0;
      _pinLockedUntilUtc = null;
      ref
          .read(activeStaffSessionProvider.notifier)
          .setSession(await _toStaffSession(matched));
      if (ref.mounted) state = state.copyWith(isBusy: false, clearError: true);
      return true;
    } on Exception catch (e) {
      if (ref.mounted) {
        state = state.copyWith(isBusy: false, errorMessage: 'فشل التبديل برمز PIN: $e');
      }
      return false;
    }
  }

  Future<bool> loginWithBiometric(String userId) async {
    final UserRow? user = await (_db.select(_db.users)
          ..where(($UsersTable t) => t.id.equals(userId) & t.isActive.equals(true) & t.deletedAt.isNull()))
        .getSingleOrNull();
    if (user == null) {
      if (ref.mounted) state = state.copyWith(errorMessage: 'الحساب غير نشط أو غير موجود.');
      return false;
    }
    ref.read(activeStaffSessionProvider.notifier).setSession(await _toStaffSession(user));
    if (ref.mounted) state = state.copyWith(isBusy: false, clearError: true);
    return true;
  }

  void clearError() => state = state.copyWith(clearError: true);

  void logout() {
    ref.read(activeStaffSessionProvider.notifier).clear();
    state = state.copyWith(clearError: true);
  }

  Future<StaffSession> _toStaffSession(UserRow user) async {
    final TenantRow? tenant = await (_db.select(
      _db.tenants,
    )..where(($TenantsTable t) => t.id.equals(user.tenantId))).getSingleOrNull();
    String branchId = user.branchId ?? '';
    if (branchId.isEmpty) {
      final BranchRow? mainBranch =
          await (_db.select(_db.branches)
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
      businessName: tenant?.businessName ?? state.businessName,
      permissions: parsedPerms,
      hasPin: user.pinHash != null && user.pinHash!.isNotEmpty,
    );
  }
}

final NotifierProvider<AuthController, AuthGateState> authProvider =
    NotifierProvider<AuthController, AuthGateState>(AuthController.new);
