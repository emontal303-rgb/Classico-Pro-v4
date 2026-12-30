import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/security/access_control_service.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Multi-branch viewing mode matching `FEATURE_AUDIT_V3.md §5 & §8`.
enum BranchSelectionMode { local, all, specific }

class BranchScopeState {
  const BranchScopeState({
    this.multiBranchEnabled = false,
    this.mode = BranchSelectionMode.local,
    this.selectedBranchId,
    this.localBranchId = '',
    this.branches = const <BranchRow>[],
  });

  final bool multiBranchEnabled;
  final BranchSelectionMode mode;
  final String? selectedBranchId;
  final String localBranchId;
  final List<BranchRow> branches;

  /// `null` means all branches (no filter).
  String? get effectiveBranchId => switch (mode) {
    BranchSelectionMode.all => null,
    BranchSelectionMode.local =>
      localBranchId.isEmpty ? null : localBranchId,
    BranchSelectionMode.specific => selectedBranchId,
  };

  /// Enforces `وضع الاطلاع فقط 🔒` whenever inspecting all branches or a
  /// remote branch other than the current device's local branch.
  bool get isReadOnlyView =>
      multiBranchEnabled &&
      (mode == BranchSelectionMode.all ||
          (mode == BranchSelectionMode.specific &&
              selectedBranchId != localBranchId));

  String get activeLabel {
    return switch (mode) {
      BranchSelectionMode.all => 'كل الفروع',
      BranchSelectionMode.local => 'الفرع الحالي (محلي)',
      BranchSelectionMode.specific =>
        branches
            .where((BranchRow b) => b.id == selectedBranchId)
            .map((BranchRow b) => b.name)
            .firstOrNull ??
            'فرع محدد',
    };
  }

  BranchScopeState copyWith({
    bool? multiBranchEnabled,
    BranchSelectionMode? mode,
    String? selectedBranchId,
    bool clearSelectedBranch = false,
    String? localBranchId,
    List<BranchRow>? branches,
  }) {
    return BranchScopeState(
      multiBranchEnabled: multiBranchEnabled ?? this.multiBranchEnabled,
      mode: mode ?? this.mode,
      selectedBranchId: clearSelectedBranch
          ? null
          : (selectedBranchId ?? this.selectedBranchId),
      localBranchId: localBranchId ?? this.localBranchId,
      branches: branches ?? this.branches,
    );
  }
}

class BranchScopeController extends Notifier<BranchScopeState> {
  @override
  BranchScopeState build() => const BranchScopeState();

  AppDatabase get _db => ref.read(appDatabaseProvider);
  StaffSession? get _staff => ref.read(activeStaffSessionProvider);

  Future<void> hydrate() async {
    final StaffSession? staff = _staff;
    if (staff == null) return;
    final TenantRow? tenant = await (_db.select(
      _db.tenants,
    )..where(($TenantsTable t) => t.id.equals(staff.tenantId))).getSingleOrNull();
    final List<BranchRow> rows =
        await (_db.select(_db.branches)
              ..where(
                ($BranchesTable t) =>
                    t.tenantId.equals(staff.tenantId) & t.deletedAt.isNull(),
              )
              ..orderBy(<OrderingTerm Function($BranchesTable)>[
                ($BranchesTable t) => OrderingTerm.desc(t.isMain),
                ($BranchesTable t) => OrderingTerm.asc(t.name),
              ]))
            .get();
    if (!ref.mounted) return;
    final BranchScopeState next = BranchScopeState(
      multiBranchEnabled: tenant?.multiBranchEnabled ?? false,
      localBranchId: staff.branchId,
      branches: rows,
    );
    state = next;
    ref
        .read(readOnlyBranchViewProvider.notifier)
        .setReadOnly(next.isReadOnlyView);
  }

  Future<void> toggleMultiBranch(bool enabled) async {
    final StaffSession? staff = _staff;
    if (staff == null || !staff.isAdmin) return;
    await (_db.update(_db.tenants)
          ..where(($TenantsTable t) => t.id.equals(staff.tenantId)))
        .write(
      TenantsCompanion(
        multiBranchEnabled: Value<bool>(enabled),
        updatedAt: Value<DateTime>(DateTime.now().toUtc()),
      ),
    );
    final BranchScopeState next = state.copyWith(
      multiBranchEnabled: enabled,
      mode: enabled ? state.mode : BranchSelectionMode.local,
      clearSelectedBranch: !enabled,
    );
    state = next;
    ref
        .read(readOnlyBranchViewProvider.notifier)
        .setReadOnly(next.isReadOnlyView);
  }

  void selectLocal() {
    final BranchScopeState next = state.copyWith(
      mode: BranchSelectionMode.local,
      clearSelectedBranch: true,
    );
    state = next;
    ref
        .read(readOnlyBranchViewProvider.notifier)
        .setReadOnly(next.isReadOnlyView);
  }

  void selectAll() {
    final BranchScopeState next = state.copyWith(
      mode: BranchSelectionMode.all,
      clearSelectedBranch: true,
    );
    state = next;
    ref
        .read(readOnlyBranchViewProvider.notifier)
        .setReadOnly(next.isReadOnlyView);
  }

  void selectBranch(String branchId) {
    final BranchScopeState next = state.copyWith(
      mode: branchId == state.localBranchId
          ? BranchSelectionMode.local
          : BranchSelectionMode.specific,
      selectedBranchId: branchId,
    );
    state = next;
    ref
        .read(readOnlyBranchViewProvider.notifier)
        .setReadOnly(next.isReadOnlyView);
  }
}

final NotifierProvider<BranchScopeController, BranchScopeState>
branchScopeProvider =
    NotifierProvider<BranchScopeController, BranchScopeState>(
      BranchScopeController.new,
    );
