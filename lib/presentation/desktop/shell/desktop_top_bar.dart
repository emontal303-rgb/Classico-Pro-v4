import 'dart:async';
import 'dart:io';

import 'package:classico_pro/app/app_providers.dart';
import 'package:classico_pro/app/app_routes.dart';
import 'package:classico_pro/app/app_shell_router.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/icons/brand_assets.dart';
import 'package:classico_pro/core/operations/auth_controller.dart';
import 'package:classico_pro/core/security/access_control_service.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/settings/identity_pricing_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/desktop/auth/desktop_pin_switch_dialog.dart';
import 'package:classico_pro/presentation/desktop/shell/desktop_top_bar_controls.dart';
import 'package:classico_pro/presentation/desktop/theme/desktop_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';

/// Top navigation bar matching `docs/assets/navbar_reference.png` in RTL:
/// brand mark, all 8 destinations (`Regular` inactive / `Duotone` active),
/// `Ctrl+K` trigger, text scaler (`80%–120%`), refresh, theme, and fullscreen.
class DesktopTopBar extends ConsumerStatefulWidget {
  const DesktopTopBar({
    super.key,
    required this.currentIndex,
    required this.onSelectIndex,
  });

  final int currentIndex;
  final ValueChanged<int> onSelectIndex;

  @override
  ConsumerState<DesktopTopBar> createState() => _DesktopTopBarState();
}

class _DesktopTopBarState extends ConsumerState<DesktopTopBar>
    with WindowListener {
  bool _isFullscreen = false;

  @override
  void initState() {
    super.initState();
    if (AppShellRouter.isNativeDesktopPlatform) {
      windowManager.addListener(this);
      unawaited(_syncFullscreen());
    }
  }

  @override
  void dispose() {
    if (AppShellRouter.isNativeDesktopPlatform) {
      windowManager.removeListener(this);
    }
    super.dispose();
  }

  @override
  void onWindowEnterFullScreen() {
    if (mounted) {
      setState(() => _isFullscreen = true);
    }
  }

  @override
  void onWindowLeaveFullScreen() {
    if (mounted) {
      setState(() => _isFullscreen = false);
    }
  }

  Future<void> _syncFullscreen() async {
    try {
      final bool current = await windowManager.isFullScreen();
      if (mounted) {
        setState(() => _isFullscreen = current);
      }
    } on Exception catch (e) {
      debugPrint('DesktopTopBar fullscreen sync skipped during startup: $e');
    }
  }

  Future<void> _toggleFullscreen() async {
    if (!AppShellRouter.isNativeDesktopPlatform) {
      return;
    }
    try {
      final bool current = await windowManager.isFullScreen();
      await windowManager.setFullScreen(!current);
      if (mounted) {
        setState(() => _isFullscreen = !current);
      }
    } on Exception catch (e) {
      if (!mounted) {
        return;
      }
      ref
          .read(toastProvider.notifier)
          .warning('تعذر تبديل وضع ملء الشاشة: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final DesktopDesignSystem ds = DesktopDesignSystem.of(context);
    final double textScale = ref.watch(textScaleProvider);
    final ThemeMode themeMode = ref.watch(themeModeProvider);
    final bool isDark = themeMode == ThemeMode.dark;
    final Set<String> hiddenPages = ref.watch(hiddenSystemPagesProvider);
    final StaffSession? activeStaff = ref.watch(activeStaffSessionProvider);
    final AccessControlService access = ref.watch(accessControlProvider);

    return Container(
      height: ds.topBarHeight,
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: tokens.surfaceHeader,
        border: Border(bottom: BorderSide(color: tokens.borderSubtle)),
      ),
      child: Row(
        children: <Widget>[
          _BrandChip(tokens: tokens),
          const SizedBox(width: 20),
          Container(
            width: 1,
            height: 28,
            color: tokens.borderSubtle,
          ),
          const SizedBox(width: 18),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Row(
                children: <Widget>[
                  for (int index = 0; index < AppRoutes.destinations.length; index++)
                    if (AppRoutes.destinations[index].section == AppSection.settings
                        ? (activeStaff == null || activeStaff.isAdmin || access.canView('settings'))
                        : (!hiddenPages.contains(AppRoutes.destinations[index].section.name) &&
                            (activeStaff == null ||
                                activeStaff.isAdmin ||
                                access.canView(AppRoutes.destinations[index].section.name))))
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 10),
                        child: _DesktopNavTab(
                          destination: AppRoutes.destinations[index],
                          isActive: index == widget.currentIndex,
                          onTap: () => widget.onSelectIndex(index),
                        ),
                      ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          DesktopCommandTriggerButton(
            compact: MediaQuery.sizeOf(context).width < 1420,
            onTap: () => ref.read(commandPaletteOpenProvider.notifier).open(),
          ),
          const SizedBox(width: 4),
          DesktopScaleMenuButton(
            currentScale: textScale,
            onSelect: (double value) =>
                ref.read(textScaleProvider.notifier).setScale(value),
          ),
          DesktopToolIconButton(
            tooltip: 'تحديث العرض',
            icon: AppIcons.refresh,
            onPressed: () {
              ref.read(shellRefreshProvider.notifier).bump();
              ref
                  .read(toastProvider.notifier)
                  .info('تم تحديث الواجهة الحالية.');
            },
          ),
          DesktopToolIconButton(
            tooltip: isDark ? 'التبديل للوضع النهاري' : 'التبديل للوضع الليلي',
            icon: isDark ? AppIcons.sun : AppIcons.moon,
            onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
          ),
          DesktopToolIconButton(
            tooltip: _isFullscreen ? 'إنهاء ملء الشاشة' : 'ملء الشاشة',
            icon: _isFullscreen
                ? AppIcons.fullscreenExit
                : AppIcons.fullscreenEnter,
            onPressed: () => unawaited(_toggleFullscreen()),
          ),
          if (ref.watch(activeStaffSessionProvider) case final StaffSession staff) ...<Widget>[
            const SizedBox(width: 4),
            Tooltip(
              message: 'تبديل الكاشير برمز PIN',
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  minimumSize: const Size(0, 32),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsetsDirectional.symmetric(horizontal: 8),
                  side: BorderSide(color: tokens.success.withValues(alpha: 0.6)),
                  foregroundColor: tokens.success,
                ),
                onPressed: () => unawaited(DesktopPinSwitchDialog.show(context)),
                icon: AppIcons.build(AppIcons.user, size: 14, color: tokens.success),
                label: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 72),
                  child: Text(
                    staff.effectiveName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
            ),
            DesktopToolIconButton(
              tooltip: 'خروج',
              icon: AppIcons.signOut,
              onPressed: () => ref.read(authProvider.notifier).logout(),
            ),
          ],
        ],
      ),
    );
  }
}

class _BrandChip extends ConsumerWidget {
  const _BrandChip({required this.tokens});

  final AppTokens tokens;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final IdentityPricingState identity = ref.watch(identityPricingProvider);
    final StaffSession? staff = ref.watch(activeStaffSessionProvider);
    final String displayName = identity.businessName.trim().isNotEmpty
        ? identity.businessName.trim()
        : (staff?.businessName ?? 'Classico Pro');
    final File? customLogo =
        identity.logoPath != null && File(identity.logoPath!).existsSync()
            ? File(identity.logoPath!)
            : null;
    final Widget fallbackIcon = Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: tokens.accentSoft,
        borderRadius: BorderRadius.circular(10),
      ),
      alignment: Alignment.center,
      child: AppIcons.build(
        AppIcons.monitoringActive,
        size: 22,
        color: tokens.accent,
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: customLogo != null
              ? Image.file(
                  customLogo,
                  width: 40,
                  height: 40,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.high,
                  isAntiAlias: true,
                  errorBuilder: (BuildContext _, Object _, StackTrace? _) =>
                      fallbackIcon,
                )
              : Image.asset(
                  BrandAssets.appIconPath,
                  width: 40,
                  height: 40,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.high,
                  isAntiAlias: true,
                  errorBuilder: (BuildContext _, Object _, StackTrace? _) =>
                      fallbackIcon,
                ),
        ),
        const SizedBox(width: 10),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 170),
          child: Text(
            displayName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: tokens.accent,
              fontWeight: FontWeight.w900,
              fontSize: 17,
              letterSpacing: -0.2,
            ),
          ),
        ),
      ],
    );
  }
}

class _DesktopNavTab extends StatelessWidget {
  const _DesktopNavTab({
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
    final DesktopDesignSystem ds = DesktopDesignSystem.of(context);
    final Color activeColor = tokens.isDark
        ? tokens.accent
        : tokens.accentStrong;
    final Color foreground = isActive ? activeColor : tokens.textSecondary;

    return Tooltip(
      message: '${destination.label} (\u2066${destination.shortcutLabel}\u2069)',
      child: Material(
        color: isActive ? tokens.accentSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(ds.controlRadius + 1),
        child: InkWell(
          onTap: onTap,
          hoverColor: tokens.surfaceHover,
          borderRadius: BorderRadius.circular(ds.controlRadius + 1),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            height: ds.controlHeight,
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(ds.controlRadius + 1),
              border: Border.all(
                color: isActive ? activeColor : Colors.transparent,
                width: isActive ? 1.2 : 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                AppIcons.build(
                  isActive ? destination.activeIcon : destination.regularIcon,
                  size: 19,
                  color: foreground,
                ),
                const SizedBox(width: 6),
                Text(
                  destination.shortLabel,
                  maxLines: 1,
                  softWrap: false,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: isActive ? activeColor : tokens.textPrimary,
                    fontWeight: isActive ? FontWeight.w800 : FontWeight.w600,
                    fontSize: 14.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
