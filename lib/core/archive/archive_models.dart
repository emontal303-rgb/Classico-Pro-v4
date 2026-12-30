/// All 7 archive tabs matching `docs/FEATURE_AUDIT_V3.md §5`.
enum ArchiveTab {
  devices('archive_devices', 'الأجهزة'),
  lounge('archive_lounge', 'الصالة'),
  customers('archive_customers', 'العملاء'),
  expenses('archive_expenses', 'المصروفات'),
  salaries('archive_salaries', 'المرتبات'),
  tournaments('archive_tournaments', 'البطولات'),
  global('archive_global', 'الشامل');

  const ArchiveTab(this.permissionKey, this.label);

  final String permissionKey;
  final String label;

  static ArchiveTab fromName(String? raw) {
    for (final ArchiveTab t in ArchiveTab.values) {
      if (t.name == raw || t.permissionKey == raw) return t;
    }
    return ArchiveTab.devices;
  }
}

/// Keyset cursor (`WHERE (ts, id) < (cursorTs, cursorId)`) for O(log n) paging
/// across 10,000+–100,000+ rows (zero slow `OFFSET`!).
class ArchiveKeysetCursor {
  const ArchiveKeysetCursor({required this.timestampUtc, required this.id});

  final DateTime timestampUtc;
  final String id;
}

class ArchiveFilter {
  const ArchiveFilter({
    this.search = '',
    this.branchId,
    this.staffUserId,
    this.globalSection = 'all',
    this.pricingGroup = 'all',
    this.fromUtc,
    this.toUtc,
  });

  final String search;
  final String? branchId;
  final String? staffUserId;

  /// Used by `ArchiveTab.global`: `'all'`, `'devices'`, `'lounge'`,
  /// `'customers'`, `'expenses'`, `'salaries'`, `'tournaments'`.
  final String globalSection;

  /// Smart sub-filter matching `pricingTypeName` / device category.
  final String pricingGroup;
  final DateTime? fromUtc;
  final DateTime? toUtc;

  ArchiveFilter copyWith({
    String? search,
    String? branchId,
    bool clearBranch = false,
    String? staffUserId,
    bool clearStaff = false,
    String? globalSection,
    String? pricingGroup,
    DateTime? fromUtc,
    bool clearFrom = false,
    DateTime? toUtc,
    bool clearTo = false,
  }) {
    return ArchiveFilter(
      search: search ?? this.search,
      branchId: clearBranch ? null : (branchId ?? this.branchId),
      staffUserId: clearStaff ? null : (staffUserId ?? this.staffUserId),
      globalSection: globalSection ?? this.globalSection,
      pricingGroup: pricingGroup ?? this.pricingGroup,
      fromUtc: clearFrom ? null : (fromUtc ?? this.fromUtc),
      toUtc: clearTo ? null : (toUtc ?? this.toUtc),
    );
  }
}

class ArchiveItemVm {
  const ArchiveItemVm({
    required this.id,
    required this.tab,
    required this.occurredAtUtc,
    required this.title,
    required this.subtitle,
    required this.branchName,
    required this.actorName,
    required this.amountPiasters,
    required this.isPositive,
    this.secondaryAmountPiasters = 0,
    this.durationSeconds = 0,
    this.badgeLabel = '',
    this.isVoided = false,
    this.canReverse = false,
    this.sourceEntityId,
    this.categoryKey = '',
  });

  final String id;
  final ArchiveTab tab;
  final DateTime occurredAtUtc;
  final String title;
  final String subtitle;
  final String branchName;
  final String actorName;
  final int amountPiasters;
  final bool isPositive;
  final int secondaryAmountPiasters;
  final int durationSeconds;
  final String badgeLabel;
  final bool isVoided;
  final bool canReverse;
  final String? sourceEntityId;
  final String categoryKey;
}

class ArchivePageResult {
  const ArchivePageResult({
    required this.items,
    required this.hasMore,
    this.nextCursor,
    this.globalNetPiasters,
    this.globalInPiasters,
    this.globalOutPiasters,
  });

  final List<ArchiveItemVm> items;
  final bool hasMore;
  final ArchiveKeysetCursor? nextCursor;
  final int? globalNetPiasters;
  final int? globalInPiasters;
  final int? globalOutPiasters;
}

class ArchiveDetailLine {
  const ArchiveDetailLine({
    required this.title,
    required this.qtyLabel,
    required this.amountPiasters,
    this.unitPricePiasters,
  });

  final String title;
  final String qtyLabel;
  final int amountPiasters;
  final int? unitPricePiasters;
}

class ArchiveDetailVm {
  const ArchiveDetailVm({
    required this.item,
    required this.metaPairs,
    required this.lines,
    required this.totalPiasters,
    this.timeDetailLabel,
    this.timeCostPiasters = 0,
  });

  final ArchiveItemVm item;
  final List<({String label, String value})> metaPairs;
  final List<ArchiveDetailLine> lines;
  final int totalPiasters;
  final String? timeDetailLabel;
  final int timeCostPiasters;
}

class ArchiveState {
  const ArchiveState({
    this.activeTab = ArchiveTab.devices,
    this.filter = const ArchiveFilter(),
    this.items = const <ArchiveItemVm>[],
    this.hasMore = false,
    this.nextCursor,
    this.isLoading = false,
    this.isLoadingMore = false,
    this.errorMessage,
    this.queryElapsedMs = 0,
    this.globalNetPiasters = 0,
    this.globalInPiasters = 0,
    this.globalOutPiasters = 0,
    this.staffOptions = const <({String id, String label})>[],
    this.pricingGroupOptions = const <String>[],
  });

  final ArchiveTab activeTab;
  final ArchiveFilter filter;
  final List<ArchiveItemVm> items;
  final bool hasMore;
  final ArchiveKeysetCursor? nextCursor;
  final bool isLoading;
  final bool isLoadingMore;
  final String? errorMessage;
  final int queryElapsedMs;
  final int globalNetPiasters;
  final int globalInPiasters;
  final int globalOutPiasters;
  final List<({String id, String label})> staffOptions;
  final List<String> pricingGroupOptions;

  ArchiveState copyWith({
    ArchiveTab? activeTab,
    ArchiveFilter? filter,
    List<ArchiveItemVm>? items,
    bool? hasMore,
    ArchiveKeysetCursor? nextCursor,
    bool clearCursor = false,
    bool? isLoading,
    bool? isLoadingMore,
    String? errorMessage,
    bool clearError = false,
    int? queryElapsedMs,
    int? globalNetPiasters,
    int? globalInPiasters,
    int? globalOutPiasters,
    List<({String id, String label})>? staffOptions,
    List<String>? pricingGroupOptions,
  }) {
    return ArchiveState(
      activeTab: activeTab ?? this.activeTab,
      filter: filter ?? this.filter,
      items: items ?? this.items,
      hasMore: hasMore ?? this.hasMore,
      nextCursor: clearCursor ? null : (nextCursor ?? this.nextCursor),
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      queryElapsedMs: queryElapsedMs ?? this.queryElapsedMs,
      globalNetPiasters: globalNetPiasters ?? this.globalNetPiasters,
      globalInPiasters: globalInPiasters ?? this.globalInPiasters,
      globalOutPiasters: globalOutPiasters ?? this.globalOutPiasters,
      staffOptions: staffOptions ?? this.staffOptions,
      pricingGroupOptions: pricingGroupOptions ?? this.pricingGroupOptions,
    );
  }
}
