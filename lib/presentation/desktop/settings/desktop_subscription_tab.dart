import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/settings/subscription_admin_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/desktop/licensing/desktop_license_activation_card.dart';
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

    return ListView(
      children: <Widget>[
        const DesktopLicenseActivationCard(),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsetsDirectional.all(14),
          decoration: BoxDecoration(
            color: tokens.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: tokens.borderSubtle),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  AppIcons.build(AppIcons.devices, size: 18, color: tokens.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'الأجهزة المرتبطة بالشجرة (${state.linkedDevices.length})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'تحديث',
                    onPressed: () =>
                        ref.read(subscriptionAdminProvider.notifier).refresh(),
                    icon: AppIcons.build(AppIcons.refresh, size: 17),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (state.linkedDevices.isEmpty)
                Text(
                  'يعمل هذا الجهاز حالياً كجهاز مستقل محلي.',
                  style: Theme.of(context).textTheme.bodySmall,
                )
              else
                for (final TenantDeviceRow d in state.linkedDevices)
                  Container(
                    margin: const EdgeInsetsDirectional.only(bottom: 6),
                    padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.surfaceElevated,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: tokens.borderSubtle),
                    ),
                    child: Row(
                      children: <Widget>[
                        AppIcons.build(
                          d.platform == 'android'
                              ? AppIcons.mobile
                              : AppIcons.desktop,
                          size: 18,
                          color: d.isActive ? tokens.accent : tokens.textMuted,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                d.deviceLabel.isEmpty ? d.deviceSerial : d.deviceLabel,
                                style: const TextStyle(fontWeight: FontWeight.w700),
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
                        if (!d.isMaster && isAdmin)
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
                      ],
                    ),
                  ),
              if (state.pendingRequests.isNotEmpty) ...<Widget>[
                const SizedBox(height: 10),
                Text(
                  'طلبات ربط معلّقة (${state.pendingRequests.length})',
                  style: TextStyle(color: tokens.warning, fontWeight: FontWeight.w800),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
