import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/settings/analytics_controller.dart';
import 'package:classico_pro/core/settings/branch_scope_controller.dart';
import 'package:classico_pro/core/settings/identity_pricing_controller.dart';
import 'package:classico_pro/core/settings/system_admin_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/mobile/settings/mobile_import_backup_button.dart';
import 'package:classico_pro/presentation/mobile/updates/mobile_update_banner.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

export 'package:classico_pro/presentation/mobile/settings/mobile_activity_subscription_tabs.dart';

class MobileAnalyticsTab extends ConsumerStatefulWidget {
  const MobileAnalyticsTab({super.key});

  @override
  ConsumerState<MobileAnalyticsTab> createState() => _MobileAnalyticsTabState();
}

class _MobileAnalyticsTabState extends ConsumerState<MobileAnalyticsTab> {
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(
      () => ref
          .read(analyticsProvider.notifier)
          .refresh(branchId: ref.read(branchScopeProvider).effectiveBranchId),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final BiAnalyticsSnapshot? snap = ref.watch(analyticsProvider).snapshot;
    if (snap == null) return const Center(child: CircularProgressIndicator());

    return ListView(
      padding: const EdgeInsetsDirectional.all(14),
      children: <Widget>[
        _Card(
          title: 'ملخص الأداء',
          child: Column(
            children: <Widget>[
              _Line('الإيرادات', snap.totalRevenuePiasters, tokens.success),
              _Line('المصروفات والرواتب', snap.totalOutflowPiasters, tokens.danger),
              _Line(
                'صافي الربح',
                snap.netProfitPiasters,
                tokens.isDark ? tokens.accent : tokens.accentStrong,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _Card(
          title: 'نسبة الأجهزة مقابل الصالة',
          child: SizedBox(
            height: 160,
            child: (snap.psRevenuePiasters + snap.loungeRevenuePiasters) <= 0
                ? Center(
                    child: Text(
                      'لا توجد مبيعات في هذه الفترة.',
                      style: TextStyle(color: tokens.textMuted),
                    ),
                  )
                : PieChart(
                    PieChartData(
                      centerSpaceRadius: 30,
                      sections: <PieChartSectionData>[
                        if (snap.psRevenuePiasters > 0)
                          PieChartSectionData(
                            value: snap.psRevenuePiasters.toDouble(),
                            color: tokens.accent,
                            title: 'أجهزة',
                            titleStyle: TextStyle(
                              color: tokens.onAccent,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        if (snap.loungeRevenuePiasters > 0)
                          PieChartSectionData(
                            value: snap.loungeRevenuePiasters.toDouble(),
                            color: tokens.purple,
                            title: 'صالة',
                            titleStyle: TextStyle(
                              color: tokens.onAccent,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 10),
        _Card(
          title: 'أكثر الأصناف مبيعاً',
          child: Column(
            children: snap.topItems
                .map((e) => _Line('${e.label} (×${e.count})', e.primaryPiasters, tokens.textPrimary))
                .toList(growable: false),
          ),
        ),
        const SizedBox(height: 10),
        _Card(
          title: 'أعلى 5 عملاء مديونية',
          child: Column(
            children: snap.top5Debtors
                .map((e) => _Line(e.label, e.primaryPiasters, tokens.danger))
                .toList(growable: false),
          ),
        ),
      ],
    );
  }
}

class MobileIdentityTab extends ConsumerStatefulWidget {
  const MobileIdentityTab({super.key});

  @override
  ConsumerState<MobileIdentityTab> createState() => _MobileIdentityTabState();
}

class _MobileIdentityTabState extends ConsumerState<MobileIdentityTab> {
  final TextEditingController _nameCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() async {
      await ref.read(identityPricingProvider.notifier).refresh();
      if (mounted) {
        _nameCtrl.text = ref.read(identityPricingProvider).businessName;
      }
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final IdentityPricingState state = ref.watch(identityPricingProvider);
    final bool readOnly = ref.watch(branchScopeProvider).isReadOnlyView;
    return ListView(
      padding: const EdgeInsetsDirectional.all(14),
      children: <Widget>[
        TextField(
          controller: _nameCtrl,
          enabled: !readOnly,
          decoration: const InputDecoration(labelText: 'اسم النشاط التجاري'),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 48,
          child: FilledButton(
            onPressed: readOnly
                ? null
                : () async {
              final err = await ref
                  .read(identityPricingProvider.notifier)
                  .updateBusinessName(_nameCtrl.text);
              if (!mounted) return;
              if (err != null) {
                ref.read(toastProvider.notifier).error(err);
              } else {
                ref.read(toastProvider.notifier).success('تم حفظ اسم النشاط.');
              }
            },
            child: const Text('حفظ الاسم'),
          ),
        ),
        const SizedBox(height: 14),
        Text('فئات تسعير الأجهزة', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        for (final pt in state.pricingTypes)
          Card(
            margin: const EdgeInsetsDirectional.only(bottom: 6),
            child: ListTile(
              title: Text(pt.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              trailing: Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  Money.fromPiasters(pt.hourlyRatePiasters).formatEgp(),
                  style: AppTypography.tabular(
                    TextStyle(color: tokens.accent, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class MobileSystemTab extends ConsumerStatefulWidget {
  const MobileSystemTab({super.key});

  @override
  ConsumerState<MobileSystemTab> createState() => _MobileSystemTabState();
}

class _MobileSystemTabState extends ConsumerState<MobileSystemTab> {
  static const List<({String key, String label, AppIcon icon})> _toggles =
      <({String key, String label, AppIcon icon})>[
        (key: 'monitoring', label: 'الأجهزة والغرف', icon: AppIcons.monitoringActive),
        (key: 'lounge', label: 'الصالة والكاشير', icon: AppIcons.loungeActive),
        (key: 'customers', label: 'حسابات العملاء', icon: AppIcons.customersActive),
        (key: 'expenses', label: 'المصروفات', icon: AppIcons.expensesActive),
        (key: 'archive', label: 'الأرشيف', icon: AppIcons.archiveActive),
        (key: 'menu', label: 'قائمة الأسعار', icon: AppIcons.menuActive),
      ];

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(
      () => ref.read(systemAdminProvider.notifier).refresh(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final SystemAdminState state = ref.watch(systemAdminProvider);
    final bool isAdmin = ref.watch(activeStaffSessionProvider)?.isAdmin ?? false;
    final bool readOnly = ref.watch(branchScopeProvider).isReadOnlyView;
    final bool canEdit = isAdmin && !readOnly;
    return ListView(
      padding: const EdgeInsetsDirectional.all(14),
      children: <Widget>[
        for (final t in _toggles)
          SwitchListTile(
            secondary: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: !state.hiddenPages.contains(t.key)
                    ? tokens.accentSoft
                    : tokens.surfaceHeader,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(
                child: AppIcons.build(
                  t.icon,
                  size: 20,
                  color: !state.hiddenPages.contains(t.key)
                      ? (tokens.isDark ? tokens.accent : tokens.accentStrong)
                      : tokens.textMuted,
                ),
              ),
            ),
            title: Text(t.label, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(
              !state.hiddenPages.contains(t.key) ? 'ظاهرة في القائمة' : 'مخفية',
              style: TextStyle(
                fontSize: 12,
                color: !state.hiddenPages.contains(t.key)
                    ? tokens.success
                    : tokens.textMuted,
              ),
            ),
            value: !state.hiddenPages.contains(t.key),
            onChanged: canEdit
                ? (bool v) => ref
                      .read(systemAdminProvider.notifier)
                      .togglePageVisibility(t.key, v)
                : null,
          ),
        const SizedBox(height: 10),
        SizedBox(
          height: 48,
          child: FilledButton.icon(
            onPressed: (!canEdit || state.isBusy)
                ? null
                : () => ref.read(systemAdminProvider.notifier).runSmartCacheClean(),
            icon: AppIcons.build(AppIcons.broom, size: 18, color: tokens.onAccent),
            label: const Text('تنظيف الكاش الذكي'),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 48,
          child: OutlinedButton.icon(
            onPressed: (!canEdit || state.isBusy)
                ? null
                : () => ref.read(systemAdminProvider.notifier).createLocalBackupNow(),
            icon: AppIcons.build(AppIcons.hardDrive, size: 18),
            label: const Text('حفظ نسخة احتياطية (.cbk.gz)'),
          ),
        ),
        const SizedBox(height: 8),
        MobileImportBackupButton(enabled: canEdit && !state.isBusy),
        const MobileUpdateCard(),
        if (state.errorMessage != null) ...<Widget>[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsetsDirectional.all(10),
            decoration: BoxDecoration(
              color: tokens.dangerSoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              state.errorMessage!,
              style: TextStyle(color: tokens.danger, fontWeight: FontWeight.w700),
            ),
          ),
        ],
        if (state.statusMessage != null) ...<Widget>[
          const SizedBox(height: 8),
          Text(
            state.statusMessage!,
            style: TextStyle(color: tokens.success, fontWeight: FontWeight.w700),
          ),
        ],
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    return Container(
      padding: const EdgeInsetsDirectional.all(12),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.piasters, this.color);

  final String label;
  final int piasters;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.symmetric(vertical: 3),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Text(
            Money.fromPiasters(piasters).formatEgp(),
            style: AppTypography.tabular(
              TextStyle(fontWeight: FontWeight.w800, color: color),
            ),
          ),
        ),
      ],
    ),
  );
}
