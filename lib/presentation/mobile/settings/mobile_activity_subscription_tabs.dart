import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/security/license_service.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/settings/activity_audit_controller.dart';
import 'package:classico_pro/core/settings/branch_scope_controller.dart';
import 'package:classico_pro/core/settings/subscription_admin_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/presentation/mobile/licensing/mobile_license_activation_card.dart';
import 'package:classico_pro/presentation/mobile/settings/mobile_link_device_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MobileActivityTab extends ConsumerStatefulWidget {
  const MobileActivityTab({super.key});

  @override
  ConsumerState<MobileActivityTab> createState() => _MobileActivityTabState();
}

class _MobileActivityTabState extends ConsumerState<MobileActivityTab> {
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
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final ActivityAuditState state = ref.watch(activityAuditProvider);

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 8),
          child: TextField(
            decoration: const InputDecoration(
              hintText: 'بحث في سجل النشاط...',
              isDense: true,
              prefixIcon: Icon(AppIcons.search, size: 18),
            ),
            onChanged: (String v) => ref
                .read(activityAuditProvider.notifier)
                .refresh(
                  branchId: ref.read(branchScopeProvider).effectiveBranchId,
                  search: v,
                ),
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsetsDirectional.fromSTEB(14, 0, 14, 16),
            itemCount: state.items.length + (state.hasMore ? 1 : 0),
            itemBuilder: (BuildContext _, int i) {
              if (i >= state.items.length) {
                return Padding(
                  padding: const EdgeInsetsDirectional.only(top: 8),
                  child: SizedBox(
                    height: 48,
                    child: OutlinedButton(
                      onPressed: () =>
                          ref.read(activityAuditProvider.notifier).loadMore(),
                      child: const Text('تحميل المزيد'),
                    ),
                  ),
                );
              }
              final item = state.items[i];
              final DateTime dt = item.createdAtUtc.toLocal();
              final String stamp =
                  '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
                  '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
              final (Color fg, Color bg) = switch (item.severity) {
                'critical' => (tokens.danger, tokens.dangerSoft),
                'warning' => (tokens.warning, tokens.warningSoft),
                _ => (tokens.info, tokens.infoSoft),
              };
              return Card(
                margin: const EdgeInsetsDirectional.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsetsDirectional.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Container(
                            padding: const EdgeInsetsDirectional.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: bg,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              item.action,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: fg,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              stamp,
                              style: AppTypography.tabular(
                                TextStyle(fontSize: 12, color: tokens.textMuted),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        item.summary,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${item.actorName} · ${item.branchName}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class MobileSubscriptionTab extends ConsumerStatefulWidget {
  const MobileSubscriptionTab({super.key});

  @override
  ConsumerState<MobileSubscriptionTab> createState() =>
      _MobileSubscriptionTabState();
}

class _MobileSubscriptionTabState extends ConsumerState<MobileSubscriptionTab> {
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(
      () => ref.read(subscriptionAdminProvider.notifier).refresh(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final SubscriptionAdminState state = ref.watch(subscriptionAdminProvider);
    final bool isAdmin = ref.watch(activeStaffSessionProvider)?.isAdmin ?? false;
    final LicenseState license = ref.watch(licenseProvider);
    final bool canLink = isAdmin && !license.isLinkedSubordinate;

    return ListView(
      padding: const EdgeInsetsDirectional.all(14),
      children: <Widget>[
        const MobileLicenseActivationCard(),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsetsDirectional.all(14),
          decoration: BoxDecoration(
            color: tokens.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: tokens.borderSubtle),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  AppIcons.build(
                    AppIcons.devices,
                    size: 20,
                    color: tokens.isDark ? tokens.accent : tokens.accentStrong,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'ربط الأجهزة والصلاحيات (${state.linkedDevices.length} / ${license.maxDevices})',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'تحديث',
                    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                    onPressed: () =>
                        ref.read(subscriptionAdminProvider.notifier).refresh(),
                    icon: AppIcons.build(AppIcons.refresh, size: 18),
                  ),
                ],
              ),
              if (canLink) ...<Widget>[
                const SizedBox(height: 8),
                SizedBox(
                  height: 48,
                  child: FilledButton.icon(
                    onPressed: state.linkedDevices.length >= license.maxDevices
                        ? null
                        : () => showMobileLinkDeviceSheet(context, ref),
                    icon: AppIcons.build(AppIcons.add, size: 18, color: tokens.onAccent),
                    label: const Text('ربط جهاز موظف جديد'),
                  ),
                ),
              ],
              if (state.outgoingRequests.isNotEmpty) ...<Widget>[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsetsDirectional.all(10),
                  decoration: BoxDecoration(
                    color: tokens.warningSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text(
                        'طلبات بانتظار الموافقة (${state.outgoingRequests.length})',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: tokens.warning,
                        ),
                      ),
                      for (final OutgoingLinkRequest r in state.outgoingRequests)
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                '${r.employeeName} — ${r.targetSerial}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                            TextButton(
                              onPressed: () => ref
                                  .read(subscriptionAdminProvider.notifier)
                                  .cancelOutgoingRequest(r.id),
                              child: Text('إلغاء', style: TextStyle(color: tokens.danger)),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
              if (state.linkedDevices.isEmpty)
                Padding(
                  padding: const EdgeInsetsDirectional.symmetric(vertical: 8),
                  child: Text(
                    'لا توجد أجهزة فرعية مرتبطة حالياً.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                )
              else
                for (final d in state.linkedDevices)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      d.deviceLabel.isEmpty ? d.deviceSerial : d.deviceLabel,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(d.deviceSerial),
                    ),
                    value: d.isActive,
                    onChanged: d.isMaster
                        ? null
                        : (bool v) => ref
                              .read(subscriptionAdminProvider.notifier)
                              .toggleDeviceActive(d, v),
                  ),
            ],
          ),
        ),
      ],
    );
  }
}
