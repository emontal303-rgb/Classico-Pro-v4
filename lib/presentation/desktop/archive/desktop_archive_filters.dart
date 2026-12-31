import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/archive/archive_controller.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Filter bar and global net KPI pills for [DesktopArchiveView].
class DesktopArchiveFilterBar extends ConsumerWidget {
  const DesktopArchiveFilterBar({
    super.key,
    required this.searchController,
    required this.state,
  });

  final TextEditingController searchController;
  final ArchiveState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = AppTokens.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        SizedBox(
          width: 220,
          child: TextField(
            controller: searchController,
            decoration: const InputDecoration(
              hintText: 'بحث سريع...',
              isDense: true,
              prefixIcon: Icon(AppIcons.search, size: 16),
            ),
            onSubmitted: (String v) => ref
                .read(archiveProvider.notifier)
                .applyFilter(state.filter.copyWith(search: v)),
          ),
        ),
        if (state.activeTab == ArchiveTab.global)
          SizedBox(
            width: 150,
            child: DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: state.filter.globalSection,
              decoration: const InputDecoration(labelText: 'القسم', isDense: true),
              items: const <DropdownMenuItem<String>>[
                DropdownMenuItem(value: 'all', child: Text('الكل')),
                DropdownMenuItem(value: 'devices', child: Text('الأجهزة')),
                DropdownMenuItem(value: 'lounge', child: Text('الصالة')),
                DropdownMenuItem(value: 'customers', child: Text('العملاء')),
                DropdownMenuItem(value: 'expenses', child: Text('المصروفات')),
                DropdownMenuItem(value: 'salaries', child: Text('المرتبات')),
                DropdownMenuItem(value: 'tournaments', child: Text('البطولات')),
              ],
              onChanged: (String? v) => ref
                  .read(archiveProvider.notifier)
                  .applyFilter(state.filter.copyWith(globalSection: v ?? 'all')),
            ),
          ),
        if (state.activeTab == ArchiveTab.devices ||
            state.activeTab == ArchiveTab.global)
          SizedBox(
            width: 150,
            child: DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue:
                  state.pricingGroupOptions.contains(state.filter.pricingGroup)
                  ? state.filter.pricingGroup
                  : 'all',
              decoration: const InputDecoration(labelText: 'الفئة', isDense: true),
              items: <DropdownMenuItem<String>>[
                const DropdownMenuItem(value: 'all', child: Text('الكل')),
                for (final String opt in state.pricingGroupOptions)
                  DropdownMenuItem(value: opt, child: Text(opt)),
              ],
              onChanged: (String? v) => ref
                  .read(archiveProvider.notifier)
                  .applyFilter(state.filter.copyWith(pricingGroup: v ?? 'all')),
            ),
          ),
        SizedBox(
          width: 150,
          child: DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: state.filter.staffUserId ?? '__all__',
            decoration: const InputDecoration(labelText: 'المسؤول', isDense: true),
            items: <DropdownMenuItem<String>>[
              const DropdownMenuItem(value: '__all__', child: Text('الكل')),
              for (final s in state.staffOptions)
                DropdownMenuItem(value: s.id, child: Text(s.label)),
            ],
            onChanged: (String? v) => ref
                .read(archiveProvider.notifier)
                .applyFilter(
                  state.filter.copyWith(
                    staffUserId: v == '__all__' ? null : v,
                    clearStaff: v == '__all__',
                  ),
                ),
          ),
        ),
        OutlinedButton.icon(
          onPressed: () {
            searchController.clear();
            ref.read(archiveProvider.notifier).resetFilters();
          },
          icon: AppIcons.build(AppIcons.refresh, size: 15),
          label: const Text('إعادة ضبط'),
        ),
        Container(
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: tokens.infoSoft,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              '${state.items.length} سجل · ${state.queryElapsedMs} ms',
              style: AppTypography.tabular(
                Theme.of(context).textTheme.labelSmall ??
                    const TextStyle(fontSize: 12),
              ).copyWith(color: tokens.info, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }
}

class DesktopArchiveGlobalPills extends StatelessWidget {
  const DesktopArchiveGlobalPills({super.key, required this.state});

  final ArchiveState state;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    return Row(
      children: <Widget>[
        _pill(context, 'إجمالي الداخل', state.globalInPiasters, tokens.success, tokens.successSoft),
        const SizedBox(width: 8),
        _pill(context, 'إجمالي الخارج', state.globalOutPiasters, tokens.danger, tokens.dangerSoft),
        const SizedBox(width: 8),
        _pill(
          context,
          'الصافي العام',
          state.globalNetPiasters,
          tokens.isDark ? tokens.accent : tokens.accentStrong,
          tokens.accentSoft,
        ),
      ],
    );
  }

  Widget _pill(BuildContext context, String label, int piasters, Color c, Color bg) => Expanded(
    child: Container(
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Text(label, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: c)),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              Money.fromPiasters(piasters).formatEgp(),
              style: AppTypography.tabular(
                Theme.of(context).textTheme.labelLarge ?? const TextStyle(fontSize: 13),
              ).copyWith(color: c, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    ),
  );
}
