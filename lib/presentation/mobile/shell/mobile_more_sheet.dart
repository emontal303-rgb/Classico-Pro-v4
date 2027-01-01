import 'dart:async';

import 'package:classico_pro/app/app_providers.dart';
import 'package:classico_pro/app/app_routes.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/access_control_service.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/connectivity_service.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/mobile/theme/mobile_tokens.dart';
import 'package:classico_pro/presentation/mobile/tournaments/mobile_tournaments_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Touch-friendly bottom sheet hosting secondary routes (`المصروفات`,
/// `الأرشيف`, `فحص الأذرع`, `لوحة الإدارة`) and quick shell preferences.
class MobileMoreSheet extends ConsumerWidget {
  const MobileMoreSheet({super.key, required this.currentBranchIndex});

  final int currentBranchIndex;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = AppTokens.of(context);
    final MobileDesignSystem ms = MobileDesignSystem.of(context);
    final double textScale = ref.watch(textScaleProvider);
    final ThemeMode themeMode = ref.watch(themeModeProvider);
    final ConnectionSnapshot connection = ref.watch(connectivityProvider);
    final bool isDark = themeMode == ThemeMode.dark;
    final (Color connColor, AppIcon connIcon) = switch (connection.kind) {
      ConnectionStatusKind.online => (tokens.success, AppIcons.wifiHigh),
      ConnectionStatusKind.weak => (tokens.warning, AppIcons.cloudWarning),
      ConnectionStatusKind.offline => (tokens.danger, AppIcons.wifiSlash),
      ConnectionStatusKind.checking => (tokens.textMuted, AppIcons.clock),
    };

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsetsDirectional.fromSTEB(
          ms.screenPadding,
          4,
          ms.screenPadding,
          20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'أقسام أخرى وإعدادات العرض',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                Chip(
                  avatar: AppIcons.build(
                    connIcon,
                    size: 16,
                    color: connColor,
                  ),
                  label: Text(
                    connection.arabicLabel,
                    style: Theme.of(
                      context,
                    ).textTheme.labelMedium?.copyWith(color: connColor),
                  ),
                  backgroundColor: tokens.surfaceElevated,
                  side: BorderSide(color: tokens.borderSubtle),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 8),
              child: _TournamentsTile(
                onTap: () {
                  final NavigatorState nav = Navigator.of(context);
                  nav.pop();
                  unawaited(
                    nav.push(
                      MaterialPageRoute<void>(
                        builder: (_) => const MobileTournamentsSheet(),
                      ),
                    ),
                  );
                },
              ),
            ),
            for (final AppDestination d in <AppDestination>[
              ...AppRoutes.mobileSecondary.where((x) => x.section == AppSection.menu),
              ...AppRoutes.mobileSecondary.where((x) => x.section != AppSection.menu),
            ])
              if (d.section != AppSection.gamepad &&
                  ((d.section == AppSection.settings &&
                          (ref.watch(activeStaffSessionProvider) == null ||
                              ref.watch(activeStaffSessionProvider)!.isAdmin ||
                              ref.watch(accessControlProvider).canView('settings'))) ||
                      (d.section != AppSection.settings &&
                          !ref
                              .watch(hiddenSystemPagesProvider)
                              .contains(d.section.name) &&
                          (ref.watch(activeStaffSessionProvider) == null ||
                              ref.watch(activeStaffSessionProvider)!.isAdmin ||
                              ref
                                  .watch(accessControlProvider)
                                  .canView(d.section.name)))))
                Padding(
                  padding: const EdgeInsetsDirectional.only(bottom: 8),
                  child: _SecondaryRouteTile(
                    destination: d,
                    isActive:
                        AppRoutes.destinations.indexOf(d) == currentBranchIndex,
                    onTap: () {
                      Navigator.of(context).pop(
                        AppRoutes.destinations.indexOf(d),
                      );
                    },
                  ),
                ),
            const SizedBox(height: 8),
            Divider(color: tokens.borderSubtle),
            const SizedBox(height: 12),
            Text(
              'حجم الخط (\u2066${AppTypography.formatScalePercent(textScale)}\u2069)',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: AppTypography.supportedScales
                  .map(
                    (double scale) {
                      final bool selected = (scale - textScale).abs() < 0.01;
                      final Color activeColor = tokens.isDark
                          ? tokens.accent
                          : tokens.accentStrong;
                      return ChoiceChip(
                        label: Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            AppTypography.formatScalePercent(scale),
                            style: AppTypography.tabular(
                              Theme.of(context).textTheme.labelMedium ??
                                  const TextStyle(fontSize: 12),
                            ).copyWith(
                              color: selected
                                  ? activeColor
                                  : tokens.textPrimary,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                        selected: selected,
                        selectedColor: tokens.accentSoft,
                        checkmarkColor: activeColor,
                        onSelected: (_) => ref
                            .read(textScaleProvider.notifier)
                            .setScale(scale),
                      );
                    },
                  )
                  .toList(growable: false),
            ),
            const SizedBox(height: 14),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      ref.read(themeModeProvider.notifier).toggle();
                    },
                    icon: AppIcons.build(
                      isDark ? AppIcons.sun : AppIcons.moon,
                      size: 18,
                      color: tokens.textPrimary,
                    ),
                    label: Text(isDark ? 'الوضع النهاري' : 'الوضع الليلي'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      unawaited(_handleConnectivityRefresh(context, ref));
                    },
                    icon: AppIcons.build(
                      AppIcons.refresh,
                      size: 18,
                      color: tokens.textPrimary,
                    ),
                    label: const Text('فحص الاتصال'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TournamentsTile extends StatelessWidget {
  const _TournamentsTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final MobileDesignSystem ms = MobileDesignSystem.of(context);

    return Material(
      color: tokens.warningSoft,
      borderRadius: BorderRadius.circular(ms.controlRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(ms.controlRadius),
        child: Container(
          constraints: BoxConstraints(minHeight: ms.primaryActionHeight),
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: 14,
            vertical: 10,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(ms.controlRadius),
            border: Border.all(
              color: tokens.warning.withValues(alpha: 0.45),
            ),
          ),
          child: Row(
            children: <Widget>[
              AppIcons.build(
                AppIcons.trophy,
                size: 22,
                color: tokens.warning,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'البطولات',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: tokens.warning,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'تنظيم البطولات، التسجيل بـ QR، والجداول',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AppIcons.build(
                AppIcons.caretEnd,
                size: 16,
                color: tokens.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SecondaryRouteTile extends StatelessWidget {
  const _SecondaryRouteTile({
    required this.destination,
    required this.isActive,
    required this.onTap,
  });

  final AppDestination destination;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final MobileDesignSystem ms = MobileDesignSystem.of(context);

    return Material(
      color: isActive ? tokens.accentSoft : tokens.surfaceElevated,
      borderRadius: BorderRadius.circular(ms.controlRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(ms.controlRadius),
        child: Container(
          constraints: BoxConstraints(minHeight: ms.primaryActionHeight),
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: 14,
            vertical: 10,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(ms.controlRadius),
            border: Border.all(
              color: isActive ? tokens.accent : tokens.borderSubtle,
            ),
          ),
          child: Row(
            children: <Widget>[
              AppIcons.build(
                isActive ? destination.activeIcon : destination.regularIcon,
                size: 22,
                color: isActive ? tokens.accent : tokens.textSecondary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      destination.label,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: isActive
                            ? (tokens.isDark ? tokens.accent : tokens.accentStrong)
                            : tokens.textPrimary,
                      ),
                    ),
                    Text(
                      destination.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AppIcons.build(
                AppIcons.caretEnd,
                size: 16,
                color: tokens.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _handleConnectivityRefresh(
  BuildContext context,
  WidgetRef ref,
) async {
  await ref.read(connectivityProvider.notifier).refresh();
  if (!context.mounted) {
    return;
  }
  final ConnectionSnapshot snap = ref.read(connectivityProvider);
  final ToastController toasts = ref.read(toastProvider.notifier);
  if (snap.kind == ConnectionStatusKind.offline) {
    toasts.warning('الشبكة غير متصلة حالياً (${snap.transportLabel}).');
  } else if (snap.kind == ConnectionStatusKind.weak) {
    toasts.warning('الاتصال ضعيف حالياً (${snap.transportLabel}).');
  } else {
    toasts.success('الشبكة متصلة (${snap.transportLabel}).');
  }
}
