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
import 'package:classico_pro/presentation/desktop/settings/desktop_identity_tab.dart';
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

/// All 9 Settings / Admin tabs matching `docs/FEATURE_AUDIT_V3.md §8`.
enum SettingsTab {
  staff('settings_staff', 'الموظفون', AppIcons.users),
  salaries('settings_salaries', 'المرتبات', AppIcons.wallet),
  journal('settings_journal', 'اليومية', AppIcons.notebook),
  reports('settings_reports', 'التقارير', AppIcons.chartBar),
  analytics('settings_analytics', 'ذكاء الأعمال (BI)', AppIcons.chartLine),
  activity('settings_activity', 'سجل النشاط', AppIcons.history),
  identity('settings_identity', 'الهوية والتسعير', AppIcons.palette),
  system('settings_system', 'النظام', AppIcons.sliders),
  subscription('settings_subscription', 'اشتراكي', AppIcons.key);

  const SettingsTab(this.permissionKey, this.label, this.icon);

  final String permissionKey;
  final String label;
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
      case SettingsTab.identity:
      case SettingsTab.system:
      case SettingsTab.subscription:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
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

    return Padding(
      padding: EdgeInsetsDirectional.all(ds.panelPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: DesktopBranchScopeBar(onChanged: _onBranchScopeChanged),
              ),
              Container(
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: tokens.accentSoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    'v4.0.0-Pro',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: accentFg,
                    ),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: ds.sectionGap * 0.7),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: allowed.map((SettingsTab tab) {
                final bool selected = tab == effective;
                return Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ChoiceChip(
                    avatar: AppIcons.build(
                      tab.icon,
                      size: 15,
                      color: selected ? accentFg : tokens.textSecondary,
                    ),
                    label: Text(tab.label),
                    selected: selected,
                    onSelected: (_) => _selectTab(tab),
                  ),
                );
              }).toList(growable: false),
            ),
          ),
          SizedBox(height: ds.sectionGap * 0.8),
          Expanded(
            child: switch (effective) {
              SettingsTab.staff => const DesktopStaffTab(),
              SettingsTab.salaries => const DesktopSalariesTab(),
              SettingsTab.journal => const DesktopJournalTab(),
              SettingsTab.reports => const DesktopReportsTab(),
              SettingsTab.analytics => const DesktopAnalyticsTab(),
              SettingsTab.activity => const DesktopActivityTab(),
              SettingsTab.identity => const DesktopIdentityTab(),
              SettingsTab.system => const DesktopSystemTab(),
              SettingsTab.subscription => const DesktopSubscriptionTab(),
            },
          ),
        ],
      ),
    );
  }
}
