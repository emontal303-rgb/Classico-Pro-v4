import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/operations/operations_providers.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AuditLogItemVm {
  const AuditLogItemVm({
    required this.id,
    required this.createdAtUtc,
    required this.actorName,
    required this.branchName,
    required this.action,
    required this.severity,
    required this.summary,
  });

  final String id;
  final DateTime createdAtUtc;
  final String actorName;
  final String branchName;
  final String action;
  final String severity;
  final String summary;
}

class ActivityAuditState {
  const ActivityAuditState({
    this.isLoading = false,
    this.search = '',
    this.items = const <AuditLogItemVm>[],
    this.hasMore = false,
    this.lastCreatedAtUtc,
    this.lastId,
    this.errorMessage,
  });

  final bool isLoading;
  final String search;
  final List<AuditLogItemVm> items;
  final bool hasMore;
  final DateTime? lastCreatedAtUtc;
  final String? lastId;
  final String? errorMessage;

  ActivityAuditState copyWith({
    bool? isLoading,
    String? search,
    List<AuditLogItemVm>? items,
    bool? hasMore,
    DateTime? lastCreatedAtUtc,
    String? lastId,
    bool clearCursor = false,
    String? errorMessage,
    bool clearError = false,
  }) => ActivityAuditState(
    isLoading: isLoading ?? this.isLoading,
    search: search ?? this.search,
    items: items ?? this.items,
    hasMore: hasMore ?? this.hasMore,
    lastCreatedAtUtc: clearCursor ? null : (lastCreatedAtUtc ?? this.lastCreatedAtUtc),
    lastId: clearCursor ? null : (lastId ?? this.lastId),
    errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
  );
}

/// Read-only Keyset viewer for immutable `audit_logs` (no delete action allowed
/// because SQLite & Postgres triggers enforce append-only immutability!).
class ActivityAuditController extends Notifier<ActivityAuditState> {
  static const int _pageSize = 50;

  @override
  ActivityAuditState build() => const ActivityAuditState();

  AppDatabase get _db => ref.read(appDatabaseProvider);
  StaffSession? get _staff => ref.read(activeStaffSessionProvider);

  Future<void> refresh({String? search, String? branchId}) async {
    final String q = search ?? state.search;
    state = state.copyWith(search: q, clearCursor: true);
    await _loadPage(reset: true, branchId: branchId);
  }

  Future<void> loadMore({String? branchId}) async {
    if (!state.hasMore || state.isLoading) return;
    await _loadPage(reset: false, branchId: branchId);
  }

  Future<void> _loadPage({required bool reset, String? branchId}) async {
    final StaffSession? session = _staff;
    if (session == null) return;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final Map<String, String> staffMap = await loadStaffNameMap(
        _db,
        session.tenantId,
      );
      final List<BranchRow> branches = await (_db.select(
        _db.branches,
      )..where(($BranchesTable t) => t.tenantId.equals(session.tenantId))).get();
      final Map<String, String> branchMap = <String, String>{
        for (final BranchRow b in branches) b.id: b.name,
      };

      final String q = state.search.trim().toLowerCase();
      final DateTime? cDt = reset ? null : state.lastCreatedAtUtc;
      final String? cId = reset ? null : state.lastId;

      final List<AuditLogRow> rows =
          await (_db.select(_db.auditLogs)
                ..where(($AuditLogsTable t) {
                  Expression<bool> p = t.tenantId.equals(session.tenantId);
                  if (branchId != null) p = p & t.branchId.equals(branchId);
                  if (q.isNotEmpty) {
                    p =
                        p &
                        (t.action.lower().like('%$q%') |
                            t.summary.lower().like('%$q%'));
                  }
                  if (cDt != null && cId != null) {
                    p =
                        p &
                        (t.createdAt.isSmallerThanValue(cDt) |
                            (t.createdAt.equals(cDt) &
                                t.id.isSmallerThanValue(cId)));
                  }
                  return p;
                })
                ..orderBy(<OrderingTerm Function($AuditLogsTable)>[
                  ($AuditLogsTable t) => OrderingTerm.desc(t.createdAt),
                  ($AuditLogsTable t) => OrderingTerm.desc(t.id),
                ])
                ..limit(_pageSize + 1))
              .get();

      final bool hasMore = rows.length > _pageSize;
      final List<AuditLogRow> pageRows = hasMore
          ? rows.sublist(0, _pageSize)
          : rows;
      final List<AuditLogItemVm> mapped = pageRows
          .map(
            (AuditLogRow r) => AuditLogItemVm(
              id: r.id,
              createdAtUtc: r.createdAt,
              actorName: staffMap[r.actorUserId] ?? 'النظام',
              branchName: branchMap[r.branchId] ?? 'الرئيسي',
              action: r.action,
              severity: r.severity,
              summary: r.summary,
            ),
          )
          .toList(growable: false);

      if (!ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        items: reset ? mapped : <AuditLogItemVm>[...state.items, ...mapped],
        hasMore: hasMore,
        lastCreatedAtUtc: pageRows.isEmpty ? null : pageRows.last.createdAt,
        lastId: pageRows.isEmpty ? null : pageRows.last.id,
        clearCursor: pageRows.isEmpty,
      );
    } on Exception catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'تعذر تحميل سجل النشاط: $e',
      );
    }
  }
}

final NotifierProvider<ActivityAuditController, ActivityAuditState>
activityAuditProvider =
    NotifierProvider<ActivityAuditController, ActivityAuditState>(
      ActivityAuditController.new,
    );
