import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/archive/archive_controller.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/access_control_service.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/settings/branch_scope_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/desktop/archive/desktop_archive_detail_dialog.dart';
import 'package:classico_pro/presentation/desktop/archive/desktop_archive_filters.dart';
import 'package:classico_pro/presentation/desktop/common/desktop_data_grid.dart';
import 'package:classico_pro/presentation/desktop/settings/desktop_branch_scope_bar.dart';
import 'package:classico_pro/presentation/desktop/theme/desktop_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Windows Desktop 7-tab Archive with strict Keyset Cursor Pagination.
class DesktopArchiveView extends ConsumerStatefulWidget {
  const DesktopArchiveView({super.key});

  @override
  ConsumerState<DesktopArchiveView> createState() => _DesktopArchiveViewState();
}

class _DesktopArchiveViewState extends ConsumerState<DesktopArchiveView> {
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() async {
      await ref.read(branchScopeProvider.notifier).hydrate();
      final String? bid = ref.read(branchScopeProvider).effectiveBranchId;
      await ref.read(archiveProvider.notifier).hydrate(branchScopeId: bid);
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final DesktopDesignSystem ds = DesktopDesignSystem.of(context);
    final ArchiveState state = ref.watch(archiveProvider);
    final BranchScopeState branch = ref.watch(branchScopeProvider);
    final AccessControlService acl = ref.watch(accessControlProvider);
    final bool canReverse =
        (ref.watch(activeStaffSessionProvider)?.isAdmin ?? false) &&
        !branch.isReadOnlyView;

    return Padding(
      padding: EdgeInsetsDirectional.all(ds.panelPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DesktopBranchScopeBar(
            onChanged: (String? branchId) =>
                ref.read(archiveProvider.notifier).syncBranchScope(branchId),
          ),
          SizedBox(height: ds.sectionGap * 0.7),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: ArchiveTab.values
                  .where((ArchiveTab t) => acl.canView(t.permissionKey))
                  .map(
                    (ArchiveTab tab) => Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: ChoiceChip(
                        label: Text(tab.label),
                        selected: state.activeTab == tab,
                        onSelected: (_) =>
                            ref.read(archiveProvider.notifier).setTab(tab),
                      ),
                    ),
                  )
                  .toList(growable: false),
            ),
          ),
          SizedBox(height: ds.sectionGap * 0.7),
          DesktopArchiveFilterBar(searchController: _searchCtrl, state: state),
          if (state.activeTab == ArchiveTab.global) ...<Widget>[
            SizedBox(height: ds.sectionGap * 0.6),
            DesktopArchiveGlobalPills(state: state),
          ],
          SizedBox(height: ds.sectionGap * 0.7),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: tokens.surface,
                borderRadius: BorderRadius.circular(ds.cardRadius),
                border: Border.all(color: tokens.borderSubtle),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Expanded(
                    child: state.isLoading && state.items.isEmpty
                        ? const Center(child: CircularProgressIndicator())
                        : DesktopDataGrid(
                            minWidth: 760,
                            columns: const <DesktopGridColumn>[
                              DesktopGridColumn(label: 'التاريخ والوقت', fixedWidth: 132),
                              DesktopGridColumn(label: 'البيان', flex: 2),
                              DesktopGridColumn(label: 'الفرع', fixedWidth: 100),
                              DesktopGridColumn(label: 'المسؤول', fixedWidth: 110),
                              DesktopGridColumn(label: 'الحالة', fixedWidth: 96),
                              DesktopGridColumn(label: 'المبلغ', fixedWidth: 110, alignment: AlignmentDirectional.centerEnd),
                              DesktopGridColumn(label: 'إجراءات', fixedWidth: 116, alignment: AlignmentDirectional.center),
                            ],
                            rows: state.items
                                .map((ArchiveItemVm item) => _buildRow(item, tokens, canReverse))
                                .toList(growable: false),
                          ),
                  ),
                  if (state.hasMore)
                    Padding(
                      padding: const EdgeInsetsDirectional.all(8),
                      child: Center(
                        child: OutlinedButton.icon(
                          onPressed: state.isLoadingMore
                              ? null
                              : () => ref.read(archiveProvider.notifier).loadMore(),
                          icon: AppIcons.build(AppIcons.arrowDown, size: 15),
                          label: Text(
                            state.isLoadingMore
                                ? 'جارٍ التحميل...'
                                : 'تحميل 50 سجل إضافي (Keyset)',
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  DesktopGridRow _buildRow(ArchiveItemVm item, AppTokens tokens, bool canReverse) {
    final DateTime dt = item.occurredAtUtc.toLocal();
    final String stamp =
        '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    return DesktopGridRow(
      key: ValueKey<String>('${item.tab.name}_${item.id}'),
      leadingAccentColor: item.isVoided ? tokens.danger : null,
      cells: <Widget>[
        Directionality(
          textDirection: TextDirection.ltr,
          child: Text(stamp, style: AppTypography.tabular(const TextStyle(fontSize: 12))),
        ),
        Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
                decoration: item.isVoided ? TextDecoration.lineThrough : null,
              ),
            ),
            Text(
              item.subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        Text(item.branchName, maxLines: 1, overflow: TextOverflow.ellipsis),
        Text(item.actorName, maxLines: 1, overflow: TextOverflow.ellipsis),
        Container(
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
            color: item.isVoided
                ? tokens.dangerSoft
                : (item.isPositive ? tokens.successSoft : tokens.warningSoft),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            item.badgeLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: item.isVoided
                  ? tokens.danger
                  : (item.isPositive ? tokens.success : tokens.warning),
            ),
          ),
        ),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Text(
            Money.fromPiasters(item.amountPiasters).formatEgp(),
            style: AppTypography.tabular(
              TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: item.isVoided
                    ? tokens.textMuted
                    : (item.isPositive ? tokens.success : tokens.danger),
              ),
            ),
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            IconButton(
              tooltip: 'عرض التفاصيل والطباعة',
              onPressed: () async {
                final ArchiveDetailVm detail = await ref
                    .read(archiveProvider.notifier)
                    .loadDetail(item);
                if (!mounted) return;
                await showDesktopArchiveDetailDialog(context, ref, detail);
              },
              icon: AppIcons.build(AppIcons.eye, size: 17, color: tokens.accent),
            ),
            if (canReverse && item.canReverse)
              IconButton(
                tooltip: 'إلغاء بقيد عكسي',
                onPressed: () => _confirmReverse(item),
                icon: AppIcons.build(
                  AppIcons.arrowCounterClockwise,
                  size: 17,
                  color: tokens.danger,
                ),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _confirmReverse(ArchiveItemVm item) async {
    final TextEditingController reasonCtrl = TextEditingController();
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('إلغاء بقيد عكسي (Append-Only)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text('سيتم إنشاء قيد عكسي لإلغاء «${item.title}» دون حذف السجل الأصلي.'),
            const SizedBox(height: 10),
            TextField(
              controller: reasonCtrl,
              decoration: const InputDecoration(labelText: 'سبب الإلغاء', isDense: true),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('تراجع')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('تأكيد القيد العكسي')),
        ],
      ),
    );
    final String reason = reasonCtrl.text;
    reasonCtrl.dispose();
    if (confirmed != true) return;
    final String? err = await ref
        .read(archiveProvider.notifier)
        .reverseItem(item: item, reason: reason);
    if (!mounted) return;
    if (err != null) {
      ref.read(toastProvider.notifier).error(err);
    } else {
      ref.read(toastProvider.notifier).success('تم تنفيذ القيد العكسي بنجاح.');
    }
  }
}
