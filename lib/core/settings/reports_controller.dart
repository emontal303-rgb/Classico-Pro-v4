import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/operations/operations_providers.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/settings/reports_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

export 'package:classico_pro/core/settings/reports_service.dart';

class ReportsState {
  const ReportsState({
    this.isLoading = false,
    this.filter = const ReportFilter(),
    this.result,
    this.staffOptions = const <({String id, String label})>[],
    this.pricingOptions = const <String>[],
    this.errorMessage,
  });

  final bool isLoading;
  final ReportFilter filter;
  final ReportSummaryResult? result;
  final List<({String id, String label})> staffOptions;
  final List<String> pricingOptions;
  final String? errorMessage;

  ReportsState copyWith({
    bool? isLoading,
    ReportFilter? filter,
    ReportSummaryResult? result,
    List<({String id, String label})>? staffOptions,
    List<String>? pricingOptions,
    String? errorMessage,
    bool clearError = false,
  }) => ReportsState(
    isLoading: isLoading ?? this.isLoading,
    filter: filter ?? this.filter,
    result: result ?? this.result,
    staffOptions: staffOptions ?? this.staffOptions,
    pricingOptions: pricingOptions ?? this.pricingOptions,
    errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
  );
}

class ReportsController extends Notifier<ReportsState> {
  @override
  ReportsState build() => const ReportsState();

  ReportsService get _service => ReportsService(ref.read(appDatabaseProvider));
  StaffSession? get _staff => ref.read(activeStaffSessionProvider);

  Future<void> hydrate({String? branchId}) async {
    final StaffSession? session = _staff;
    if (session == null) return;
    final db = ref.read(appDatabaseProvider);
    final Map<String, String> staffMap = await loadStaffNameMap(
      db,
      session.tenantId,
    );
    final pricing = await db.operationsDao.listPricingTypes(session.tenantId);
    final DateTime now = DateTime.now();
    final ReportFilter initial = ReportFilter(
      fromUtc: DateTime(now.year, now.month, 1).toUtc(),
      toUtc: now.toUtc().add(const Duration(days: 1)),
      branchId: branchId,
    );
    state = state.copyWith(
      filter: initial,
      staffOptions: staffMap.entries
          .map((MapEntry<String, String> e) => (id: e.key, label: e.value))
          .toList(growable: false),
      pricingOptions: pricing.map((p) => p.name).toSet().toList(growable: false),
    );
    await applyFilter(initial);
  }

  Future<void> applyFilter(ReportFilter next) async {
    final StaffSession? session = _staff;
    if (session == null) return;
    state = state.copyWith(isLoading: true, filter: next, clearError: true);
    try {
      final ReportSummaryResult res = await _service.computeReport(
        tenantId: session.tenantId,
        filter: next,
      );
      if (!ref.mounted) return;
      state = state.copyWith(isLoading: false, result: res);
    } on Exception catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'تعذر احتساب التقرير: $e',
      );
    }
  }

  Future<void> resetAll() async {
    await applyFilter(ReportFilter(branchId: state.filter.branchId));
  }

  /// Recomputes report KPI cards silently when already loaded after a
  /// financial mutation in Expenses or Customers/Credit pages.
  Future<void> refreshIfLoaded() async {
    if (state.result == null) return;
    await applyFilter(state.filter);
  }
}

final NotifierProvider<ReportsController, ReportsState> reportsProvider =
    NotifierProvider<ReportsController, ReportsState>(ReportsController.new);
