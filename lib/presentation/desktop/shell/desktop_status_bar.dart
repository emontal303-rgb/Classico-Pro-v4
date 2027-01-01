import 'dart:async';

import 'package:classico_pro/app/app_providers.dart';
import 'package:classico_pro/app/app_routes.dart';
import 'package:classico_pro/core/config/app_config.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/security/license_service.dart';
import 'package:classico_pro/core/sync/sync_controller.dart';
import 'package:classico_pro/core/sync/sync_models.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/connectivity_service.dart';
import 'package:classico_pro/core/updates/update_controller.dart';
import 'package:classico_pro/presentation/desktop/sync/desktop_sync_center_dialog.dart';
import 'package:classico_pro/presentation/desktop/theme/desktop_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Compact CountMarble-inspired bottom status bar for Desktop Command Center.
class DesktopStatusBar extends ConsumerWidget {
  const DesktopStatusBar({super.key, required this.activeDestination});

  final AppDestination activeDestination;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = AppTokens.of(context);
    final DesktopDesignSystem ds = DesktopDesignSystem.of(context);
    final ConnectionSnapshot connection = ref.watch(connectivityProvider);
    final SyncStatusSnapshot sync = ref.watch(syncProvider);
    final LicenseState license = ref.watch(licenseProvider);
    final double textScale = ref.watch(textScaleProvider);
    final String version = ref.watch(appVersionProvider).maybeWhen(
          data: (String v) => v,
          orElse: () => AppConfig.appVersion,
        );

    final Color connColor = switch (connection.kind) {
      ConnectionStatusKind.online => tokens.success,
      ConnectionStatusKind.weak => tokens.warning,
      ConnectionStatusKind.offline => tokens.danger,
      ConnectionStatusKind.checking => tokens.textMuted,
    };
    final String connLabel = switch (connection.kind) {
      ConnectionStatusKind.online =>
        sync.realtimeConnected ? 'متصل · مزامنة لحظية' : 'متصل',
      _ => connection.arabicLabel,
    };
    final int days = license.remainingDays;
    final bool isTrial = license.status == LicenseStatus.trialActive;
    final bool isExpired = !license.isAllowed;
    final Color licColor = isExpired
        ? tokens.danger
        : (isTrial || days <= 14 ? tokens.warning : tokens.accentStrong);
    final Color licFg = isExpired
        ? tokens.danger
        : (isTrial || days <= 14
              ? tokens.warning
              : (tokens.isDark ? tokens.accent : tokens.accentStrong));
    final String licText = isExpired
        ? 'الترخيص: منتهي'
        : (isTrial ? 'تجريبي: $days يوم' : 'الترخيص: $days يوم');
    final TextStyle? baseStyle = Theme.of(context).textTheme.labelSmall;
    final Color brandFg = tokens.isDark ? tokens.accent : tokens.accentStrong;

    return Container(
      height: ds.statusBarHeight,
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: tokens.surfaceHeader,
        border: Border(top: BorderSide(color: tokens.borderSubtle)),
      ),
      child: Row(
        children: <Widget>[
          Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(4),
            child: InkWell(
              onTap: () => unawaited(DesktopSyncCenterDialog.show(context)),
              hoverColor: tokens.surfaceHover,
              borderRadius: BorderRadius.circular(4),
              child: Padding(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: 6,
                  vertical: 2,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: connColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      sync.queuedTotal > 0
                          ? '$connLabel (${sync.queuedTotal})'
                          : connLabel,
                      style: baseStyle?.copyWith(
                        fontSize: 11.5,
                        color: tokens.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (sync.needsReviewCount > 0) ...<Widget>[
                      const SizedBox(width: 5),
                      AppIcons.build(
                        AppIcons.warning,
                        size: 13,
                        color: tokens.danger,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          _VerticalRule(color: tokens.borderSubtle),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              AppIcons.build(AppIcons.shield, size: 14, color: licColor),
              const SizedBox(width: 5),
              Text(
                licText,
                style: AppTypography.tabular(
                  (baseStyle ?? const TextStyle(fontSize: 11.5)).copyWith(
                    fontSize: 11.5,
                    color: licFg,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const Spacer(),
          Flexible(
            child: Text(
              'Ctrl+K بحث سريع  ·  F5 مزامنة',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: baseStyle?.copyWith(
                fontSize: 11.5,
                color: tokens.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            'التكبير ${AppTypography.formatScalePercent(textScale)}',
            style: AppTypography.tabular(
              (baseStyle ?? const TextStyle(fontSize: 11.5)).copyWith(
                fontSize: 11.5,
                color: tokens.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          _VerticalRule(color: tokens.borderSubtle),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              'Classico Pro - Light ERP + POS  |  v${version.replaceFirst(RegExp(r'^v', caseSensitive: false), '')}',
              style: AppTypography.tabular(
                (baseStyle ?? const TextStyle(fontSize: 11.5)).copyWith(
                  fontSize: 11.5,
                  color: brandFg,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.2,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _VerticalRule extends StatelessWidget {
  const _VerticalRule({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 14,
      margin: const EdgeInsetsDirectional.symmetric(horizontal: 10),
      color: color,
    );
  }
}