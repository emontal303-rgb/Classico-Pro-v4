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
  staff('settings_staff', 'الموظفون', AppIcons.users),
  salaries('settings_salaries', 'المرتبات', AppIcons.wallet),
  journal('settings_journal', 'اليومية', AppIcons.notebook),
  reports('settings_reports', 'التقارير', AppIcons.chartBar),
  analytics('settings_analytics', 'التحليلات (BI)', AppIcons.chartLine),
  activity('settings_activity', 'سجل النشاط', AppIcons.history),
  identity('settings_identity', 'الهوية والتسعير', AppIcons.palette),
  system('settings_system', 'النظام', AppIcons.sliders),
  subscription('settings_subscription', 'اشتراكي', AppIcons.key);

  const _MobileSettingsSection(this.permissionKey, this.label, this.icon);

  final String permissionKey;
  final String label;
  final AppIcon icon;
}

class MobileSettingsView extends ConsumerStatefulWidget {
  const MobileSettingsView({super.key});

  @override
  ConsumerState<MobileSettingsView> createState() => _MobileSettingsViewState();
}

class _MobileSettingsViewState extends ConsumerState<MobileSettingsView> {
  _MobileSettingsSection _active = _MobileSettingsSection.staff;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(
      () => ref.read(branchScopeProvider.notifier).hydrate(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final AccessControlService acl = ref.watch(accessControlProvider);
    final BranchScopeState branch = ref.watch(branchScopeProvider);
    final List<_MobileSettingsSection> allowed = _MobileSettingsSection.values
        .where((s) => acl.canView(s.permissionKey))
        .toList(growable: false);
    final _MobileSettingsSection effective = allowed.contains(_active)
        ? _active
        : (allowed.isNotEmpty
              ? allowed.first
              : _MobileSettingsSection.subscription);

    return Column(
      children: <Widget>[
        if (branch.isReadOnlyView)
          Container(
            width: double.infinity,
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 14, vertical: 8),
            color: tokens.warningSoft,
            child: Text(
              'وضع الاطلاع فقط — (${branch.activeLabel})',
              style: TextStyle(color: tokens.warning, fontWeight: FontWeight.w700, fontSize: 12),
            ),
          ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: allowed.map((s) {
              final bool selected = s == effective;
              return Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: ChoiceChip(
                  avatar: AppIcons.build(
                    s.icon,
                    size: 16,
                    color: selected ? tokens.accent : tokens.textSecondary,
                  ),
                  label: Text(s.label),
                  selected: selected,
                  onSelected: (_) => setState(() => _active = s),
                ),
              );
            }).toList(growable: false),
          ),
        ),
        Expanded(
          child: switch (effective) {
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
}
