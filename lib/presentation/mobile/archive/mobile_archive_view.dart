import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/archive/archive_controller.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/access_control_service.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/settings/branch_scope_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/presentation/mobile/archive/mobile_archive_detail_sheet.dart';
import 'package:classico_pro/presentation/mobile/theme/mobile_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Touch-first Android 7-tab Archive with Keyset Cursor Pagination and detail
/// bottom sheets (`0%` shared widgets with Desktop UI).
class MobileArchiveView extends ConsumerStatefulWidget {
  const MobileArchiveView({super.key});

  @override
  ConsumerState<MobileArchiveView> createState() => _MobileArchiveViewState();
}

class _MobileArchiveViewState extends ConsumerState<MobileArchiveView> {
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() async {
      await ref.read(branchScopeProvider.notifier).hydrate();
      await ref.read(archiveProvider.notifier).hydrate(
        branchScopeId: ref.read(branchScopeProvider).effectiveBranchId,
      );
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
    final MobileDesignSystem ms = MobileDesignSystem.of(context);
    final ArchiveState state = ref.watch(archiveProvider);
    final BranchScopeState branch = ref.watch(branchScopeProvider);
    final AccessControlService acl = ref.watch(accessControlProvider);
    final bool canReverse =
        (ref.watch(activeStaffSessionProvider)?.isAdmin ?? false) &&
        !branch.isReadOnlyView;
    final Color accentFg = tokens.isDark ? tokens.accent : tokens.accentStrong;

    return Column(
      children: <Widget>[
        if (branch.isReadOnlyView)
          Container(
            width: double.infinity,
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 14, vertical: 8),
            color: tokens.warningSoft,
            child: Text(
              'وضع الاطلاع فقط — (${branch.activeLabel})',
              style: TextStyle(
                color: tokens.warning,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: ms.screenPadding,
            vertical: 8,
          ),
          child: Row(
            children: ArchiveTab.values
                .where((ArchiveTab t) => acl.canView(t.permissionKey))
                .map(
                  (ArchiveTab tab) => Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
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
        Padding(
          padding: EdgeInsetsDirectional.symmetric(horizontal: ms.screenPadding),
          child: TextField(
            controller: _searchCtrl,
            decoration: const InputDecoration(
              hintText: 'بحث في الأرشيف...',
              isDense: true,
              prefixIcon: Icon(AppIcons.search, size: 18),
            ),
            onSubmitted: (String v) => ref
                .read(archiveProvider.notifier)
                .applyFilter(state.filter.copyWith(search: v)),
          ),
        ),
        const SizedBox(height: 8),
        if (state.activeTab == ArchiveTab.global)
          Padding(
            padding: EdgeInsetsDirectional.symmetric(horizontal: ms.screenPadding),
            child: Container(
              padding: const EdgeInsetsDirectional.all(10),
              decoration: BoxDecoration(
                color: tokens.accentSoft,
                borderRadius: BorderRadius.circular(ms.controlRadius),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'الصافي العام',
                      style: TextStyle(color: accentFg, fontWeight: FontWeight.w700),
                    ),
                  ),
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      Money.fromPiasters(state.globalNetPiasters).formatEgp(),
                      style: AppTypography.tabular(
                        TextStyle(color: accentFg, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 8),
        Expanded(
          child: state.isLoading && state.items.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : state.items.isEmpty
              ? const Center(child: Text('لا توجد سجلات في هذا التبويب.'))
              : RefreshIndicator(
                  onRefresh: () =>
                      ref.read(archiveProvider.notifier).loadFirstPage(),
                  child: ListView.builder(
                    padding: EdgeInsetsDirectional.symmetric(
                      horizontal: ms.screenPadding,
                    ),
                    itemCount: state.items.length + (state.hasMore ? 1 : 0),
                    itemBuilder: (BuildContext _, int index) {
                      if (index >= state.items.length) {
                        return Padding(
                          padding: const EdgeInsetsDirectional.symmetric(vertical: 12),
                          child: SizedBox(
                            height: 48,
                            child: OutlinedButton(
                              onPressed: state.isLoadingMore
                                  ? null
                                  : () => ref
                                        .read(archiveProvider.notifier)
                                        .loadMore(),
                              child: Text(
                                state.isLoadingMore
                                    ? 'جارٍ التحميل...'
                                    : 'تحميل المزيد (50)',
                              ),
                            ),
                          ),
                        );
                      }
                      final ArchiveItemVm item = state.items[index];
                      return Card(
                        margin: const EdgeInsetsDirectional.only(bottom: 8),
                        child: ListTile(
                          minVerticalPadding: 10,
                          onTap: () => _openDetail(item, canReverse),
                          title: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              decoration: item.isVoided
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                          subtitle: Text(
                            '${item.subtitle} · ${item.actorName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: <Widget>[
                              Directionality(
                                textDirection: TextDirection.ltr,
                                child: Text(
                                  Money.fromPiasters(item.amountPiasters).formatEgp(),
                                  style: AppTypography.tabular(
                                    TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: item.isVoided
                                          ? tokens.textMuted
                                          : (item.isPositive
                                                ? tokens.success
                                                : tokens.danger),
                                    ),
                                  ),
                                ),
                              ),
                              Text(
                                item.badgeLabel,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: tokens.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }

  Future<void> _openDetail(ArchiveItemVm item, bool canReverse) async {
    final ArchiveDetailVm detail = await ref
        .read(archiveProvider.notifier)
        .loadDetail(item);
    if (!mounted) return;
    await showMobileArchiveDetailSheet(
      context: context,
      ref: ref,
      item: item,
      detail: detail,
      canReverse: canReverse,
    );
  }
}
