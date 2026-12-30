import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/settings/analytics_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

export 'package:classico_pro/core/settings/analytics_service.dart';

class AnalyticsState {
  const AnalyticsState({
    this.isLoading = false,
    this.fromUtc,
    this.toUtc,
    this.selectedItemName,
    this.itemsAsBar = false,
    this.singleItemChannelMode = false,
    this.snapshot,
    this.errorMessage,
  });

  final bool isLoading;
  final DateTime? fromUtc;
  final DateTime? toUtc;
  final String? selectedItemName;
  final bool itemsAsBar;
  final bool singleItemChannelMode;
  final BiAnalyticsSnapshot? snapshot;
  final String? errorMessage;

  AnalyticsState copyWith({
    bool? isLoading,
    DateTime? fromUtc,
    DateTime? toUtc,
    String? selectedItemName,
    bool? itemsAsBar,
    bool? singleItemChannelMode,
    BiAnalyticsSnapshot? snapshot,
    String? errorMessage,
    bool clearError = false,
  }) => AnalyticsState(
    isLoading: isLoading ?? this.isLoading,
    fromUtc: fromUtc ?? this.fromUtc,
    toUtc: toUtc ?? this.toUtc,
    selectedItemName: selectedItemName ?? this.selectedItemName,
    itemsAsBar: itemsAsBar ?? this.itemsAsBar,
    singleItemChannelMode: singleItemChannelMode ?? this.singleItemChannelMode,
    snapshot: snapshot ?? this.snapshot,
    errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
  );
}

class AnalyticsController extends Notifier<AnalyticsState> {
  @override
  AnalyticsState build() {
    final DateTime now = DateTime.now();
    return AnalyticsState(
      fromUtc: DateTime(now.year, now.month, 1).toUtc(),
      toUtc: now.toUtc().add(const Duration(days: 1)),
    );
  }

  AnalyticsService get _service =>
      AnalyticsService(ref.read(appDatabaseProvider));

  Future<void> refresh({
    DateTime? fromUtc,
    DateTime? toUtc,
    String? branchId,
    String? selectedItemName,
  }) async {
    final StaffSession? session = ref.read(activeStaffSessionProvider);
    if (session == null) return;
    final DateTime effectiveFrom =
        fromUtc ?? state.fromUtc ?? DateTime.now().toUtc().subtract(const Duration(days: 30));
    final DateTime effectiveTo =
        toUtc ?? state.toUtc ?? DateTime.now().toUtc().add(const Duration(days: 1));
    final String? itemName = selectedItemName ?? state.selectedItemName;

    state = state.copyWith(
      isLoading: true,
      fromUtc: effectiveFrom,
      toUtc: effectiveTo,
      selectedItemName: itemName,
      clearError: true,
    );
    try {
      final BiAnalyticsSnapshot snap = await _service.loadAnalytics(
        tenantId: session.tenantId,
        fromUtc: effectiveFrom,
        toUtc: effectiveTo,
        branchId: branchId,
        selectedItemName: itemName,
      );
      if (!ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        snapshot: snap,
        selectedItemName: snap.singleItemInquiry?.itemName ?? itemName,
      );
    } on Exception catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'تعذر تحميل التحليلات: $e',
      );
    }
  }

  void toggleItemsChartMode() =>
      state = state.copyWith(itemsAsBar: !state.itemsAsBar);

  void toggleSingleItemMode() => state = state.copyWith(
    singleItemChannelMode: !state.singleItemChannelMode,
  );
}

final NotifierProvider<AnalyticsController, AnalyticsState> analyticsProvider =
    NotifierProvider<AnalyticsController, AnalyticsState>(
      AnalyticsController.new,
    );
