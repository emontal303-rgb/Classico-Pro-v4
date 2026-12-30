import 'package:classico_pro/core/security/rbac_catalog.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Immutable authenticated local staff session held in memory.
///
/// Never carries password/PIN hashes. Cleared on logout and fails closed when
/// `null` inside `accessControlProvider`.
class StaffSession {
  const StaffSession({
    required this.userId,
    required this.tenantId,
    required this.branchId,
    required this.username,
    required this.displayName,
    required this.role,
    required this.isProtectedAdmin,
    required this.businessName,
    this.permissions,
    this.hasPin = false,
  });

  final String userId;
  final String tenantId;
  final String branchId;
  final String username;
  final String displayName;
  final String role;
  final bool isProtectedAdmin;
  final String businessName;
  final Map<String, AccessLevel>? permissions;
  final bool hasPin;

  bool get isAdmin => role == 'admin' || isProtectedAdmin;

  String get effectiveName =>
      displayName.trim().isNotEmpty ? displayName.trim() : username;

  String get roleLabelAr => switch (role) {
    'admin' => 'مدير النظام',
    'manager' => 'مشرف',
    'cashier' => 'كاشير',
    'waiter' => 'ويتر',
    _ => role,
  };
}

class ActiveStaffSessionController extends Notifier<StaffSession?> {
  @override
  StaffSession? build() => null;

  void setSession(StaffSession? session) {
    state = session;
  }

  void clear() {
    state = null;
  }
}

final NotifierProvider<ActiveStaffSessionController, StaffSession?>
activeStaffSessionProvider =
    NotifierProvider<ActiveStaffSessionController, StaffSession?>(
      ActiveStaffSessionController.new,
    );
