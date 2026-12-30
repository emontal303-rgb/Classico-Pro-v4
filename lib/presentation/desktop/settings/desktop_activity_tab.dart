import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/settings/activity_audit_controller.dart';
import 'package:classico_pro/core/settings/branch_scope_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/presentation/desktop/common/desktop_data_grid.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Immutable `audit_logs` viewer (no clear/delete button — SQLite & Postgres
/// triggers enforce strict append-only audit integrity).
class DesktopActivityTab extends ConsumerStatefulWidget {
  const DesktopActivityTab({super.key});

  @override
  ConsumerState<DesktopActivityTab> createState() => _DesktopActivityTabState();
}

class _DesktopActivityTabState extends ConsumerState<DesktopActivityTab> {
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(
      () => ref
          .read(activityAuditProvider.notifier)
          .refresh(branchId: ref.read(branchScopeProvider).effectiveBranchId),
    );
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final ActivityAuditState state = ref.watch(activityAuditProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            SizedBox(
              width: 260,
              child: TextField(
                controller: _searchCtrl,
                decoration: const InputDecoration(
                  hintText: 'بحث في سجل التدقيق...',
                  isDense: true,
                  prefixIcon: Icon(AppIcons.search, size: 16),
                ),
                onSubmitted: (String v) => ref
                    .read(activityAuditProvider.notifier)
                    .refresh(
                      search: v,
                      branchId: ref.read(branchScopeProvider).effectiveBranchId,
                    ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Container(
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: tokens.infoSoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: <Widget>[
                    AppIcons.build(AppIcons.shield, size: 16, color: tokens.info),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'سجل تدقيق غير قابل للتعديل أو الحذف (Append-Only Audit Trail).',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: tokens.info, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: tokens.borderSubtle),
            ),
            child: Column(
              children: <Widget>[
                Expanded(
                  child: DesktopDataGrid(
                    minWidth: 720,
                    columns: const <DesktopGridColumn>[
                      DesktopGridColumn(label: 'التاريخ والوقت', fixedWidth: 138),
                      DesktopGridColumn(label: 'المستخدم', fixedWidth: 115),
                      DesktopGridColumn(label: 'الفرع', fixedWidth: 95),
                      DesktopGridColumn(label: 'الإجراء', fixedWidth: 150),
                      DesktopGridColumn(label: 'التفاصيل', flex: 2),
                    ],
                    rows: state.items.map((AuditLogItemVm item) {
                      final Color sevColor = switch (item.severity) {
                        'critical' => tokens.danger,
                        'warning' => tokens.warning,
                        _ => tokens.info,
                      };
                      final Color sevBg = switch (item.severity) {
                        'critical' => tokens.dangerSoft,
                        'warning' => tokens.warningSoft,
                        _ => tokens.infoSoft,
                      };
                      final DateTime dt = item.createdAtUtc.toLocal();
                      return DesktopGridRow(
                        cells: <Widget>[
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
                              '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}',
                              style: AppTypography.tabular(const TextStyle(fontSize: 12)),
                            ),
                          ),
                          Text(item.actorName, maxLines: 1, overflow: TextOverflow.ellipsis),
                          Text(item.branchName, maxLines: 1, overflow: TextOverflow.ellipsis),
                          Container(
                            padding: const EdgeInsetsDirectional.symmetric(horizontal: 6, vertical: 3),
                            decoration: BoxDecoration(color: sevBg, borderRadius: BorderRadius.circular(6)),
                            child: Text(
                              item.action,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: sevColor),
                            ),
                          ),
                          Text(item.summary, maxLines: 1, overflow: TextOverflow.ellipsis),
                        ],
                      );
                    }).toList(growable: false),
                  ),
                ),
                if (state.hasMore)
                  Padding(
                    padding: const EdgeInsetsDirectional.all(8),
                    child: OutlinedButton(
                      onPressed: () => ref
                          .read(activityAuditProvider.notifier)
                          .loadMore(branchId: ref.read(branchScopeProvider).effectiveBranchId),
                      child: const Text('تحميل المزيد'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
