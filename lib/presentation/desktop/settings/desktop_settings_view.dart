import 'package:classico_pro/app/app_providers.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/access_control_service.dart';
import 'package:classico_pro/core/settings/activity_audit_controller.dart';
import 'package:classico_pro/core/settings/analytics_controller.dart';
import 'package:classico_pro/core/settings/branch_scope_controller.dart';
import 'package:classico_pro/core/settings/journal_shift_controller.dart';
import 'package:classico_pro/core/settings/reports_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/presentation/desktop/settings/desktop_activity_tab.dart';
import 'package:classico_pro/presentation/desktop/settings/desktop_analytics_tab.dart';
import 'package:classico_pro/presentation/desktop/settings/desktop_branch_scope_bar.dart';
import 'package:classico_pro/presentation/desktop/settings/desktop_journal_tab.dart';
import 'package:classico_pro/presentation/desktop/settings/desktop_reports_tab.dart';
import 'package:classico_pro/presentation/desktop/settings/desktop_salaries_tab.dart';
import 'package:classico_pro/presentation/desktop/settings/desktop_staff_tab.dart';
import 'package:classico_pro/presentation/desktop/settings/desktop_subscription_tab.dart';
import 'package:classico_pro/presentation/desktop/settings/desktop_system_tab.dart';
import 'package:classico_pro/presentation/desktop/theme/desktop_tokens.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// All 9 Desktop Settings / Admin sections grouped for the vertical
/// Stripe-style Master-Detail sidebar rail (distinct from Mobile's hub!).
enum SettingsTab {
  staff('settings_staff', 'الموظفون', 'إدارة الحسابات والصلاحيات', 'الفريق والتشغيل', AppIcons.users),
  salaries('settings_salaries', 'المرتبات', 'الرواتب والسلف والمسحوبات', 'الفريق والتشغيل', AppIcons.wallet),
  journal('settings_journal', 'اليومية', 'تقفيل الوردية وجرد الدرج', 'المالية والتحليلات', AppIcons.notebook),
  reports('settings_reports', 'التقارير', 'كشوف PDF وExcel التفصيلية', 'المالية والتحليلات', AppIcons.chartBar),
  analytics('settings_analytics', 'ذكاء الأعمال (BI)', '9 مخططات وتحليلات ربحية', 'المالية والتحليلات', AppIcons.chartLine),
  activity('settings_activity', 'سجل النشاط', 'سجل تدقيق غير قابل للتعديل', 'المالية والتحليلات', AppIcons.history),
  system('settings_system', 'النظام', 'الهوية والشعار والنسخ والكاش والتحديثات', 'الإعدادات', AppIcons.sliders),
  subscription('settings_subscription', 'اشتراكي', 'مفتاح CP1 والأجهزة المرتبطة', 'الحساب', AppIcons.key);

  const SettingsTab(
    this.permissionKey,
    this.label,
    this.subtitle,
    this.group,
    this.icon,
  );

  final String permissionKey;
  final String label;
  final String subtitle;
  final String group;
  final AppIcon icon;

  static SettingsTab fromName(String? raw) {
    for (final SettingsTab t in SettingsTab.values) {
      if (t.name == raw) return t;
    }
    return SettingsTab.staff;
  }
}

class DesktopSettingsView extends ConsumerStatefulWidget {
  const DesktopSettingsView({super.key});

  @override
  ConsumerState<DesktopSettingsView> createState() => _DesktopSettingsViewState();
}

class _DesktopSettingsViewState extends ConsumerState<DesktopSettingsView> {
  static const String _metaActiveTabKey = 'settings_active_tab';
  SettingsTab _active = SettingsTab.staff;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() async {
      await ref.read(branchScopeProvider.notifier).hydrate();
      final String? requested = ref.read(requestedSettingsTabProvider);
      if (requested != null && mounted) {
        ref.read(requestedSettingsTabProvider.notifier).clear();
        await _selectTab(SettingsTab.fromName(requested));
        return;
      }
      final db = ref.read(appDatabaseProvider);
      final CacheMetaRow? saved = await (db.select(db.cacheMeta)
            ..where(($CacheMetaTable t) => t.key.equals(_metaActiveTabKey)))
          .getSingleOrNull();
      if (mounted && saved != null) {
        setState(() => _active = SettingsTab.fromName(saved.value));
      }
    });
  }

  Future<void> _selectTab(SettingsTab tab) async {
    setState(() => _active = tab);
    final db = ref.read(appDatabaseProvider);
    await db.into(db.cacheMeta).insertOnConflictUpdate(
      CacheMetaCompanion.insert(
        key: _metaActiveTabKey,
        value: tab.name,
        updatedAt: Value<DateTime>(DateTime.now().toUtc()),
      ),
    );
  }

  void _onBranchScopeChanged(String? branchId) {
    switch (_active) {
      case SettingsTab.journal:
        ref.read(journalShiftProvider.notifier).refresh(branchId: branchId);
      case SettingsTab.reports:
        final filter = ref.read(reportsProvider).filter;
        ref.read(reportsProvider.notifier).applyFilter(
          filter.copyWith(branchId: branchId, clearBranch: branchId == null),
        );
      case SettingsTab.analytics:
        ref.read(analyticsProvider.notifier).refresh(branchId: branchId);
      case SettingsTab.activity:
        ref.read(activityAuditProvider.notifier).refresh(branchId: branchId);
      case SettingsTab.staff:
      case SettingsTab.salaries:
      case SettingsTab.system:
      case SettingsTab.subscription:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<String?>(requestedSettingsTabProvider, (
      String? _,
      String? next,
    ) {
      if (next != null && mounted) {
        ref.read(requestedSettingsTabProvider.notifier).clear();
        _selectTab(SettingsTab.fromName(next));
      }
    });
    final AppTokens tokens = AppTokens.of(context);
    final DesktopDesignSystem ds = DesktopDesignSystem.of(context);
    final AccessControlService acl = ref.watch(accessControlProvider);
    final List<SettingsTab> allowed = SettingsTab.values
        .where((SettingsTab t) => acl.canView(t.permissionKey))
        .toList(growable: false);
    final SettingsTab effective = allowed.contains(_active)
        ? _active
        : (allowed.isNotEmpty ? allowed.first : SettingsTab.subscription);
    final Color accentFg = tokens.isDark ? tokens.accent : tokens.accentStrong;

    // Preserve logical group order for the Desktop vertical sidebar rail.
    final List<String> groups = <String>[];
    for (final SettingsTab t in allowed) {
      if (!groups.contains(t.group)) groups.add(t.group);
    }

    return Padding(
      padding: EdgeInsetsDirectional.all(ds.panelPadding),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Left/Start vertical Master Sidebar Rail (Desktop-only pattern)
          Container(
            width: 256,
            padding: const EdgeInsetsDirectional.all(14),
            decoration: BoxDecoration(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(ds.cardRadius + 2),
              border: Border.all(color: tokens.borderSubtle),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: tokens.accentSoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Center(
                        child: AppIcons.build(
                          AppIcons.sliders,
                          size: 20,
                          color: accentFg,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'لوحة الإدارة',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'Classico Pro v4',
                            textDirection: TextDirection.ltr,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Divider(color: tokens.borderSubtle, height: 1),
                const SizedBox(height: 10),
                Expanded(
                  child: ListView(
                    children: <Widget>[
                      for (final String group in groups) ...<Widget>[
                        Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(8, 12, 8, 6),
                          child: Text(
                            group,
                            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                              color: tokens.textMuted,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        for (final SettingsTab tab
                            in allowed.where((SettingsTab t) => t.group == group))
                          _DesktopSidebarTile(
                            tab: tab,
                            selected: tab == effective,
                            accentFg: accentFg,
                            onTap: () => _selectTab(tab),
                          ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: ds.sectionGap),
          // Right/End spacious Workspace Canvas
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Container(
                  padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: 18,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.surface,
                    borderRadius: BorderRadius.circular(ds.cardRadius + 2),
                    border: Border.all(color: tokens.borderSubtle),
                  ),
                  child: Row(
                    children: <Widget>[
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: tokens.accentSoft,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Center(
                          child: AppIcons.build(
                            effective.icon,
                            size: 22,
                            color: accentFg,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              effective.label,
                              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              effective.subtitle,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      Flexible(
                        child: DesktopBranchScopeBar(
                          onChanged: _onBranchScopeChanged,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: ds.sectionGap),
                Expanded(
                  child: switch (effective) {
                    SettingsTab.staff => const DesktopStaffTab(),
                    SettingsTab.salaries => const DesktopSalariesTab(),
                    SettingsTab.journal => const DesktopJournalTab(),
                    SettingsTab.reports => const DesktopReportsTab(),
                    SettingsTab.analytics => const DesktopAnalyticsTab(),
                    SettingsTab.activity => const DesktopActivityTab(),
                    SettingsTab.system => const DesktopSystemTab(),
                    SettingsTab.subscription => const DesktopSubscriptionTab(),
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DesktopSidebarTile extends StatelessWidget {
  const _DesktopSidebarTile({
    required this.tab,
    required this.selected,
    required this.accentFg,
    required this.onTap,
  });

  final SettingsTab tab;
  final bool selected;
  final Color accentFg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 4),
      child: Material(
        color: selected ? tokens.accentSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          hoverColor: tokens.surfaceHover,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: BorderDirectional(
                start: BorderSide(
                  color: selected ? accentFg : Colors.transparent,
                  width: 3,
                ),
              ),
            ),
            child: Row(
              children: <Widget>[
                AppIcons.build(
                  tab.icon,
                  size: 19,
                  color: selected ? accentFg : tokens.textSecondary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    tab.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      color: selected ? tokens.textPrimary : tokens.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
