import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/access_control_service.dart';
import 'package:classico_pro/core/settings/branch_scope_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/presentation/mobile/settings/mobile_bi_system_tabs.dart';
import 'package:classico_pro/presentation/mobile/settings/mobile_journal_reports_tabs.dart';
import 'package:classico_pro/presentation/mobile/settings/mobile_staff_salaries_tabs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum _MobileSettingsSection {
  staff('settings_staff', 'الموظفون', 'الحسابات والصلاحيات', 'الفريق والتشغيل', AppIcons.users),
  salaries('settings_salaries', 'المرتبات', 'الرواتب والسلف والمسحوبات', 'الفريق والتشغيل', AppIcons.wallet),
  journal('settings_journal', 'اليومية', 'تقفيل الوردية وجرد الدرج', 'المالية والتقارير', AppIcons.notebook),
  reports('settings_reports', 'التقارير', 'كشوف PDF وExcel', 'المالية والتقارير', AppIcons.chartBar),
  analytics('settings_analytics', 'التحليلات (BI)', 'مؤشرات الأداء والربحية', 'المالية والتقارير', AppIcons.chartLine),
  activity('settings_activity', 'سجل النشاط', 'سجل العمليات المحمي', 'المالية والتقارير', AppIcons.history),
  identity('settings_identity', 'الهوية والتسعير', 'الشعار وفئات الأجهزة', 'النظام والاشتراك', AppIcons.palette),
  system('settings_system', 'النظام', 'النسخ الاحتياطية والكاش', 'النظام والاشتراك', AppIcons.sliders),
  subscription('settings_subscription', 'اشتراكي', 'مفتاح التفعيل والأجهزة', 'النظام والاشتراك', AppIcons.key);

  const _MobileSettingsSection(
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
}

/// Native Android grouped Settings Hub (`>= 60dp` touch rows with tinted icon
/// badges and push/back detail navigation — completely distinct from Desktop's
/// vertical Master-Detail sidebar rail!).
class MobileSettingsView extends ConsumerStatefulWidget {
  const MobileSettingsView({super.key});

  @override
  ConsumerState<MobileSettingsView> createState() => _MobileSettingsViewState();
}

class _MobileSettingsViewState extends ConsumerState<MobileSettingsView> {
  _MobileSettingsSection? _selected;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(
      () => ref.read(branchScopeProvider.notifier).hydrate(),
    );
  }

  Color _badgeColor(AppTokens tokens, _MobileSettingsSection s) {
    return switch (s) {
      _MobileSettingsSection.staff => tokens.info,
      _MobileSettingsSection.salaries => tokens.purple,
      _MobileSettingsSection.journal => tokens.success,
      _MobileSettingsSection.reports => tokens.accent,
      _MobileSettingsSection.analytics => tokens.warning,
      _MobileSettingsSection.activity => tokens.textSecondary,
      _MobileSettingsSection.identity => tokens.purple,
      _MobileSettingsSection.system => tokens.info,
      _MobileSettingsSection.subscription => tokens.success,
    };
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final AccessControlService acl = ref.watch(accessControlProvider);
    final BranchScopeState branch = ref.watch(branchScopeProvider);
    final List<_MobileSettingsSection> allowed = _MobileSettingsSection.values
        .where((s) => acl.canView(s.permissionKey))
        .toList(growable: false);
    final _MobileSettingsSection? active =
        (_selected != null && allowed.contains(_selected)) ? _selected : null;

    if (active != null) {
      return Column(
        children: <Widget>[
          Container(
            padding: const EdgeInsetsDirectional.fromSTEB(6, 6, 14, 6),
            decoration: BoxDecoration(
              color: tokens.surfaceHeader,
              border: Border(bottom: BorderSide(color: tokens.borderSubtle)),
            ),
            child: Row(
              children: <Widget>[
                IconButton(
                  tooltip: 'رجوع لقائمة الإدارة',
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  onPressed: () => setState(() => _selected = null),
                  icon: RotatedBox(
                    quarterTurns: 2,
                    child: AppIcons.build(
                      AppIcons.caretEnd,
                      size: 22,
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        active.label,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        active.subtitle,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: switch (active) {
              _MobileSettingsSection.staff => const MobileStaffTab(),
              _MobileSettingsSection.salaries => const MobileSalariesTab(),
              _MobileSettingsSection.journal => const MobileJournalTab(),
              _MobileSettingsSection.reports => const MobileReportsTab(),
              _MobileSettingsSection.analytics => const MobileAnalyticsTab(),
              _MobileSettingsSection.activity => const MobileActivityTab(),
              _MobileSettingsSection.identity => const MobileIdentityTab(),
              _MobileSettingsSection.system => const MobileSystemTab(),
              _MobileSettingsSection.subscription => const MobileSubscriptionTab(),
            },
          ),
        ],
      );
    }

    final List<String> groups = <String>[];
    for (final _MobileSettingsSection s in allowed) {
      if (!groups.contains(s.group)) groups.add(s.group);
    }

    return ListView(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 24),
      children: <Widget>[
        if (branch.isReadOnlyView)
          Container(
            margin: const EdgeInsetsDirectional.only(bottom: 12),
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: tokens.warningSoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              'وضع الاطلاع فقط — (${branch.activeLabel})',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: tokens.warning,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        for (final String group in groups) ...<Widget>[
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(6, 10, 6, 8),
            child: Text(
              group,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: tokens.textSecondary,
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: tokens.borderSubtle),
            ),
            child: Column(
              children: <Widget>[
                for (int i = 0; i < allowed.where((s) => s.group == group).length; i++) ...<Widget>[
                  Builder(
                    builder: (BuildContext _) {
                      final List<_MobileSettingsSection> items =
                          allowed.where((s) => s.group == group).toList(growable: false);
                      final _MobileSettingsSection s = items[i];
                      final Color tint = _badgeColor(tokens, s);
                      return Column(
                        children: <Widget>[
                          InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => setState(() => _selected = s),
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 64),
                              padding: const EdgeInsetsDirectional.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              child: Row(
                                children: <Widget>[
                                  Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(
                                      color: tint.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Center(
                                      child: AppIcons.build(s.icon, size: 22, color: tint),
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Text(
                                          s.label,
                                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          s.subtitle,
                                          style: Theme.of(context).textTheme.bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                  AppIcons.build(
                                    AppIcons.caretEnd,
                                    size: 18,
                                    color: tokens.textMuted,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (i < items.length - 1)
                            Divider(
                              color: tokens.borderSubtle,
                              height: 1,
                              indent: 70,
                              endIndent: 14,
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}
