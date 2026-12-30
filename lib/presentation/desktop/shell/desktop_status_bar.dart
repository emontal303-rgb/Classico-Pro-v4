import 'dart:async';

import 'package:classico_pro/app/app_providers.dart';
import 'package:classico_pro/app/app_routes.dart';
import 'package:classico_pro/core/config/app_config.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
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

/// Compact bottom status bar for the Windows Desktop Command Center.
class DesktopStatusBar extends ConsumerWidget {
  const DesktopStatusBar({super.key, required this.activeDestination});

  final AppDestination activeDestination;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = AppTokens.of(context);
    final DesktopDesignSystem ds = DesktopDesignSystem.of(context);
    final ConnectionSnapshot connection = ref.watch(connectivityProvider);
    final SyncStatusSnapshot sync = ref.watch(syncProvider);
    final double textScale = ref.watch(textScaleProvider);
    final ThemeMode themeMode = ref.watch(themeModeProvider);

    final Color connColor = switch (connection.kind) {
      ConnectionStatusKind.online => tokens.success,
      ConnectionStatusKind.weak => tokens.warning,
      ConnectionStatusKind.offline => tokens.danger,
      ConnectionStatusKind.checking => tokens.textMuted,
    };
    final AppIcon connIcon = switch (connection.kind) {
      ConnectionStatusKind.online => AppIcons.wifiHigh,
      ConnectionStatusKind.weak => AppIcons.cloudWarning,
      ConnectionStatusKind.offline => AppIcons.wifiSlash,
      ConnectionStatusKind.checking => AppIcons.clock,
    };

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
                    AppIcons.build(connIcon, size: 14, color: connColor),
                    const SizedBox(width: 5),
                    Text(
                      sync.queuedTotal > 0
                          ? '${connection.arabicLabel} (${sync.queuedTotal})'
                          : connection.arabicLabel,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: connColor,
                        fontWeight: FontWeight.w700,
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
          Flexible(
            child: Text(
              'القسم: ${activeDestination.label} (\u2066${activeDestination.shortcutLabel}\u2069)',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ),
          const Spacer(),
          Text(
            themeMode == ThemeMode.dark ? 'ليلي' : 'نهاري',
            style: Theme.of(context).textTheme.labelSmall,
          ),
          _VerticalRule(color: tokens.borderSubtle),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              AppTypography.formatScalePercent(textScale),
              style: AppTypography.tabular(
                Theme.of(context).textTheme.labelSmall ??
                    const TextStyle(fontSize: 11),
              ),
            ),
          ),
          _VerticalRule(color: tokens.borderSubtle),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              AppIcons.build(
                AppIcons.desktop,
                size: 13,
                color: tokens.textSecondary,
              ),
              const SizedBox(width: 4),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  'Desktop · v4 · ${ref.watch(appVersionProvider).maybeWhen(data: (String v) => v, orElse: () => AppConfig.appVersion)}',
                  style: AppTypography.tabular(
                    Theme.of(context).textTheme.labelSmall ??
                        const TextStyle(fontSize: 11),
                  ),
                ),
              ),
            ],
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
