import 'dart:convert';

import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/operations/auth_controller.dart';
import 'package:classico_pro/core/security/auth_lock_controller.dart';
import 'package:classico_pro/core/security/rbac_catalog.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

/// Public staff view model — never holds `passwordHash` or `pinHash`.
class StaffAdminVm {
  const StaffAdminVm({
    required this.id,
    required this.username,
    required this.displayName,
    required this.role,
    required this.baseSalaryPiasters,
    required this.salaryCycle,
    required this.remainingSalaryPiasters,
    required this.isActive,
    required this.isProtectedAdmin,
    required this.hasPin,
    required this.joinedAtUtc,
    required this.permissions,
  });

  final String id;
  final String username;
  final String displayName;
  final String role;
  final int baseSalaryPiasters;
  final String salaryCycle;
  final int remainingSalaryPiasters;
  final bool isActive;
  final bool isProtectedAdmin;
  final bool hasPin;
  final DateTime joinedAtUtc;
  final Map<String, AccessLevel> permissions;

  String get label =>
      displayName.trim().isNotEmpty ? displayName.trim() : username;
}

class StaffAdminState {
  const StaffAdminState({
    this.isLoading = false,
    this.search = '',
    this.staff = const <StaffAdminVm>[],
    this.errorMessage,
  });

  final bool isLoading;
  final String search;
  final List<StaffAdminVm> staff;
  final String? errorMessage;

  List<StaffAdminVm> get filtered {
    final String q = search.trim().toLowerCase();
    if (q.isEmpty) return staff;
    return staff
        .where(
          (StaffAdminVm s) =>
              s.label.toLowerCase().contains(q) ||
              s.username.toLowerCase().contains(q),
        )
        .toList(growable: false);
  }

  StaffAdminState copyWith({
    bool? isLoading,
    String? search,
    List<StaffAdminVm>? staff,
    String? errorMessage,
    bool clearError = false,
  }) {
    return StaffAdminState(
      isLoading: isLoading ?? this.isLoading,
      search: search ?? this.search,
      staff: staff ?? this.staff,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class StaffAdminController extends Notifier<StaffAdminState> {
  static const Uuid _uuid = Uuid();

  @override
  StaffAdminState build() => const StaffAdminState();

  AppDatabase get _db => ref.read(appDatabaseProvider);
  StaffSession? get _staff => ref.read(activeStaffSessionProvider);

  void setSearch(String query) => state = state.copyWith(search: query);

  Future<void> refresh() async {
    final StaffSession? session = _staff;
    if (session == null) return;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final List<UserRow> users =
          await (_db.select(_db.users)
                ..where(
                  ($UsersTable t) =>
                      t.tenantId.equals(session.tenantId) & t.deletedAt.isNull(),
                )
                ..orderBy(<OrderingTerm Function($UsersTable)>[
                  ($UsersTable t) => OrderingTerm.desc(t.isProtectedAdmin),
                  ($UsersTable t) => OrderingTerm.asc(t.username),
                ]))
              .get();

      final List<SalaryRecordRow> unsettled =
          await (_db.select(_db.salaryRecords)..where(
                ($SalaryRecordsTable t) =>
                    t.tenantId.equals(session.tenantId) &
                    t.deletedAt.isNull() &
                    t.isVoided.equals(false) &
                    t.isSettled.equals(false) &
                    t.recordType.equals('withdrawal'),
              ))
              .get();
      final Map<String, int> withdrawnByUser = <String, int>{};
      for (final SalaryRecordRow s in unsettled) {
        withdrawnByUser[s.employeeUserId] =
            (withdrawnByUser[s.employeeUserId] ?? 0) + s.amountPiasters;
      }

      if (!ref.mounted) return;
      state = StaffAdminState(
        isLoading: false,
        search: state.search,
        staff: users
            .map(
              (UserRow u) => StaffAdminVm(
                id: u.id,
                username: u.username,
                displayName: u.displayName,
                role: u.role,
                baseSalaryPiasters: u.baseSalaryPiasters,
                salaryCycle: u.salaryCycle,
                remainingSalaryPiasters:
                    (u.baseSalaryPiasters - (withdrawnByUser[u.id] ?? 0))
                        .clamp(0, 1 << 30),
                isActive: u.isActive,
                isProtectedAdmin: u.isProtectedAdmin,
                hasPin: u.pinHash != null && u.pinHash!.isNotEmpty,
                joinedAtUtc: u.joinedAt,
                permissions: _parsePerms(u),
              ),
            )
            .toList(growable: false),
      );
    } on Exception catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'تعذر تحميل الموظفين: $e',
      );
    }
  }

  Future<String?> saveStaff({
    String? existingId,
    required String username,
    required String displayName,
    String? newPassword,
    String? newPin,
    required int baseSalaryPiasters,
    required String salaryCycle,
    required String role,
  }) async {
    final StaffSession? session = _staff;
    if (session == null || !session.isAdmin) {
      return 'إدارة الموظفين متاحة للمدير فقط.';
    }
    final String cleanUser = username.trim().toLowerCase();
    if (cleanUser.length < 3) {
      return 'اسم المستخدم يجب أن يكون 3 أحرف على الأقل.';
    }
    if (existingId == null && (newPassword == null || newPassword.length < 4)) {
      return 'أدخل كلمة مرور من 4 أحرف على الأقل للموظف الجديد.';
    }
    if (newPin != null &&
        newPin.trim().isNotEmpty &&
        !RegExp(r'^\d{4,6}$').hasMatch(newPin.trim())) {
      return 'رمز PIN يجب أن يكون 4 إلى 6 أرقام.';
    }

    try {
      final DateTime nowUtc = DateTime.now().toUtc();
      if (existingId == null) {
        final String pwHash = await SecretHasher.hashSecret(newPassword!);
        final String? pinHash = (newPin != null && newPin.trim().isNotEmpty)
            ? await SecretHasher.hashSecret(newPin.trim())
            : null;
        final Map<String, AccessLevel> initialPerms = role == 'admin'
            ? RbacCatalog.allFull()
            : RbacCatalog.cashierPreset();
        await _db.into(_db.users).insert(
          UsersCompanion.insert(
            id: _uuid.v4(),
            tenantId: session.tenantId,
            branchId: Value<String?>(session.branchId.isEmpty ? null : session.branchId),
            username: cleanUser,
            displayName: Value<String>(displayName.trim()),
            passwordHash: pwHash,
            pinHash: Value<String?>(pinHash),
            role: Value<String>(role),
            baseSalaryPiasters: Value<int>(baseSalaryPiasters),
            salaryCycle: Value<String>(salaryCycle),
            permissionsJson: Value<String>(
              jsonEncode(RbacCatalog.toPermissionsPayload(initialPerms)),
            ),
            joinedAt: Value<DateTime>(nowUtc),
            createdAt: Value<DateTime>(nowUtc),
            updatedAt: Value<DateTime>(nowUtc),
          ),
        );
      } else {
        final UserRow? current = await (_db.select(
          _db.users,
        )..where(($UsersTable t) => t.id.equals(existingId))).getSingleOrNull();
        if (current == null) return 'الموظف غير موجود.';
        final String effectiveRole = current.isProtectedAdmin ? 'admin' : role;
        final String? pwHash =
            (newPassword != null && newPassword.trim().isNotEmpty)
            ? await SecretHasher.hashSecret(newPassword.trim())
            : null;
        final String? pinHash = (newPin != null && newPin.trim().isNotEmpty)
            ? await SecretHasher.hashSecret(newPin.trim())
            : null;
        await (_db.update(_db.users)
              ..where(($UsersTable t) => t.id.equals(existingId)))
            .write(
          UsersCompanion(
            username: Value<String>(current.isProtectedAdmin ? current.username : cleanUser),
            displayName: Value<String>(displayName.trim()),
            role: Value<String>(effectiveRole),
            baseSalaryPiasters: Value<int>(baseSalaryPiasters),
            salaryCycle: Value<String>(salaryCycle),
            passwordHash: pwHash != null ? Value<String>(pwHash) : const Value<String>.absent(),
            pinHash: pinHash != null ? Value<String?>(pinHash) : const Value<String?>.absent(),
            updatedAt: Value<DateTime>(nowUtc),
          ),
        );
      }
      await _logAudit(session, existingId == null ? 'staff_create' : 'staff_update', cleanUser);
      await refresh();
      await ref.read(authProvider.notifier).hydrate();
      return null;
    } on Exception catch (e) {
      return 'فشل حفظ الموظف: $e';
    }
  }

  Future<String?> updatePermissions({
    required String userId,
    required Map<String, AccessLevel> permissions,
  }) async {
    final StaffSession? session = _staff;
    if (session == null || !session.isAdmin) {
      return 'تعديل الصلاحيات متاح للمدير فقط.';
    }
    final UserRow? user = await (_db.select(
      _db.users,
    )..where(($UsersTable t) => t.id.equals(userId))).getSingleOrNull();
    if (user == null) return 'الموظف غير موجود.';
    if (user.isProtectedAdmin) return 'لا يمكن تقييد صلاحيات حساب المدير المحمي.';

    await (_db.update(_db.users)..where(($UsersTable t) => t.id.equals(userId)))
        .write(
      UsersCompanion(
        permissionsJson: Value<String>(
          jsonEncode(RbacCatalog.toPermissionsPayload(permissions)),
        ),
        updatedAt: Value<DateTime>(DateTime.now().toUtc()),
      ),
    );
    await _logAudit(session, 'staff_permissions_update', user.username);
    await refresh();
    return null;
  }

  Future<String?> softDeactivateStaff(String userId) async {
    final StaffSession? session = _staff;
    if (session == null || !session.isAdmin) return 'الإجراء متاح للمدير فقط.';
    final UserRow? user = await (_db.select(
      _db.users,
    )..where(($UsersTable t) => t.id.equals(userId))).getSingleOrNull();
    if (user == null) return 'الموظف غير موجود.';
    if (user.isProtectedAdmin) return 'لا يمكن حذف حساب المدير الرئيسي المحمي.';
    final DateTime nowUtc = DateTime.now().toUtc();
    await (_db.update(_db.users)..where(($UsersTable t) => t.id.equals(userId)))
        .write(
      UsersCompanion(
        isActive: const Value<bool>(false),
        deletedAt: Value<DateTime>(nowUtc),
        updatedAt: Value<DateTime>(nowUtc),
      ),
    );
    await _logAudit(session, 'staff_deactivate', user.username);
    await refresh();
    await ref.read(authProvider.notifier).hydrate();
    return null;
  }

  Map<String, AccessLevel> _parsePerms(UserRow u) {
    if (u.role == 'admin' || u.isProtectedAdmin) return RbacCatalog.allFull();
    if (u.permissionsJson.trim().isEmpty) return RbacCatalog.allHidden();
    try {
      final Object? decoded = jsonDecode(u.permissionsJson);
      if (decoded is Map<String, dynamic>) {
        return RbacCatalog.parseLevels(decoded);
      }
    } on FormatException {
      return RbacCatalog.allHidden();
    }
    return RbacCatalog.allHidden();
  }

  Future<void> _logAudit(StaffSession s, String action, String target) {
    return _db.accountingDao.insertAuditLog(
      AuditLogsCompanion.insert(
        id: _uuid.v4(),
        tenantId: s.tenantId,
        branchId: Value<String?>(s.branchId.isEmpty ? null : s.branchId),
        actorUserId: Value<String?>(s.userId),
        action: action,
        severity: const Value<String>('warning'),
        entityType: 'users',
        summary: Value<String>('تعديل الموظف: $target'),
        createdAt: Value<DateTime>(DateTime.now().toUtc()),
      ),
    );
  }
}

final NotifierProvider<StaffAdminController, StaffAdminState>
staffAdminProvider =
    NotifierProvider<StaffAdminController, StaffAdminState>(
      StaffAdminController.new,
    );
