import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/security/license_service.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/settings/subscription_admin_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/desktop/licensing/desktop_license_activation_card.dart';
import 'package:classico_pro/presentation/desktop/settings/desktop_link_device_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Subscription & Multi-Device tab reusing `DesktopLicenseActivationCard`
/// (`CP1.payload.signature`) alongside linked tenant devices management.
class DesktopSubscriptionTab extends ConsumerStatefulWidget {
  const DesktopSubscriptionTab({super.key});

  @override
  ConsumerState<DesktopSubscriptionTab> createState() =>
      _DesktopSubscriptionTabState();
}

class _DesktopSubscriptionTabState extends ConsumerState<DesktopSubscriptionTab> {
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

    final Color accentFg = tokens.isDark ? tokens.accent : tokens.accentStrong;

    return SingleChildScrollView(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // Right column (RTL start): License activation & status
          const Expanded(
            flex: 5,
            child: DesktopLicenseActivationCard(),
          ),
          const SizedBox(width: 14),
          // Left column (RTL end): Linked devices tree
          Expanded(
            flex: 4,
            child: Container(
              padding: const EdgeInsetsDirectional.all(16),
              decoration: BoxDecoration(
                color: tokens.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: tokens.borderSubtle),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: tokens.accentSoft,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Center(
                          child: AppIcons.build(
                            AppIcons.devices,
                            size: 19,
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
                              'ربط الأجهزة والصلاحيات',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              'إدارة الأجهزة المسموح لها بالمزامنة',
                              style: TextStyle(fontSize: 11.5, color: tokens.textMuted),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsetsDirectional.symmetric(
                          horizontal: 9,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.accentSoft,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          '${state.linkedDevices.length} / ${license.maxDevices}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: accentFg,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: 'تحديث قائمة الأجهزة',
                        onPressed: () =>
                            ref.read(subscriptionAdminProvider.notifier).refresh(),
                        icon: AppIcons.build(AppIcons.refresh, size: 17),
                      ),
                    ],
                  ),
                  if (canLink) ...<Widget>[
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      onPressed: state.linkedDevices.length >= license.maxDevices
                          ? null
                          : () => showDesktopLinkDeviceDialog(context, ref),
                      icon: AppIcons.build(AppIcons.add, size: 16, color: tokens.onAccent),
                      label: const Text('ربط جهاز موظف جديد'),
                    ),
                  ],
                  if (state.outgoingRequests.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsetsDirectional.all(10),
                      decoration: BoxDecoration(
                        color: tokens.warningSoft,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: tokens.warning.withValues(alpha: 0.45)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Text(
                            'طلبات بانتظار موافقة الموظف (${state.outgoingRequests.length})',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: tokens.warning,
                            ),
                          ),
                          const SizedBox(height: 6),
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
                                  style: TextButton.styleFrom(
                                    foregroundColor: tokens.danger,
                                    minimumSize: const Size(0, 30),
                                  ),
                                  onPressed: () async {
                                    final String? err = await ref
                                        .read(subscriptionAdminProvider.notifier)
                                        .cancelOutgoingRequest(r.id);
                                    if (mounted && err != null) {
                                      ref.read(toastProvider.notifier).error(err);
                                    }
                                  },
                                  child: const Text('إلغاء'),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Divider(color: tokens.borderSubtle, height: 1),
                  const SizedBox(height: 12),
                  if (state.linkedDevices.isEmpty)
                    Container(
                      padding: const EdgeInsetsDirectional.symmetric(
                        horizontal: 16,
                        vertical: 28,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.surfaceElevated,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: tokens.borderSubtle),
                      ),
                      child: Column(
                        children: <Widget>[
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: tokens.surfaceHeader,
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: AppIcons.build(
                                AppIcons.devices,
                                size: 24,
                                color: tokens.textMuted,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'لا توجد أجهزة فرعية مرتبطة بعد',
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'يعمل هذا الجهاز حالياً كجهاز رئيسي مستقل. عند ربط أي هاتف أو كمبيوتر آخر سيظهر هنا مباشرة.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12, color: tokens.textSecondary),
                          ),
                        ],
                      ),
                    )
                  else
                    for (final TenantDeviceRow d in state.linkedDevices)
                      Container(
                        margin: const EdgeInsetsDirectional.only(bottom: 8),
                        padding: const EdgeInsetsDirectional.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.surfaceElevated,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: d.isActive
                                ? accentFg.withValues(alpha: 0.35)
                                : tokens.borderSubtle,
                          ),
                        ),
                        child: Row(
                          children: <Widget>[
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: d.isActive
                                    ? tokens.accentSoft
                                    : tokens.surfaceHeader,
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Center(
                                child: AppIcons.build(
                                  d.platform == 'android'
                                      ? AppIcons.mobile
                                      : AppIcons.desktop,
                                  size: 18,
                                  color: d.isActive ? accentFg : tokens.textMuted,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    d.deviceLabel.isEmpty ? d.deviceSerial : d.deviceLabel,
                                    style: const TextStyle(fontWeight: FontWeight.w800),
                                  ),
                                  Directionality(
                                    textDirection: TextDirection.ltr,
                                    child: Text(
                                      '${d.deviceSerial} · ${d.role}${d.isMaster ? ' · Master' : ''}',
                                      style: Theme.of(context).textTheme.bodySmall,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (!d.isMaster && isAdmin) ...<Widget>[
                              Switch(
                                value: d.isActive,
                                onChanged: (bool v) async {
                                  final String? err = await ref
                                      .read(subscriptionAdminProvider.notifier)
                                      .toggleDeviceActive(d, v);
                                  if (mounted && err != null) {
                                    ref.read(toastProvider.notifier).error(err);
                                  }
                                },
                              ),
                              IconButton(
                                tooltip: 'إلغاء ربط الجهاز',
                                onPressed: () async {
                                  final bool? ok = await showDialog<bool>(
                                    context: context,
                                    builder: (BuildContext ctx) => AlertDialog(
                                      title: const Text('إلغاء ربط الجهاز'),
                                      content: Text('هل تريد إلغاء ربط «${d.deviceLabel.isEmpty ? d.deviceSerial : d.deviceLabel}»؟'),
                                      actions: <Widget>[
                                        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('تراجع')),
                                        FilledButton(
                                          style: FilledButton.styleFrom(backgroundColor: tokens.danger),
                                          onPressed: () => Navigator.of(ctx).pop(true),
                                          child: const Text('إلغاء الربط'),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (ok != true || !mounted) return;
                                  final String? err = await ref
                                      .read(subscriptionAdminProvider.notifier)
                                      .revokeDevice(d);
                                  if (mounted && err != null) {
                                    ref.read(toastProvider.notifier).error(err);
                                  }
                                },
                                icon: AppIcons.build(AppIcons.delete, size: 18, color: tokens.danger),
                              ),
                            ],
                          ],
                        ),
                      ),
                  if (state.pendingRequests.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsetsDirectional.all(10),
                      decoration: BoxDecoration(
                        color: tokens.warningSoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: <Widget>[
                          AppIcons.build(AppIcons.warning, size: 17, color: tokens.warning),
                          const SizedBox(width: 8),
                          Text(
                            'طلبات ربط معلّقة (${state.pendingRequests.length})',
                            style: TextStyle(color: tokens.warning, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
