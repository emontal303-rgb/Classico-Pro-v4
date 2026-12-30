import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/presentation/desktop/theme/desktop_tokens.dart';
import 'package:flutter/material.dart';

/// Compact right-side shell controls for [DesktopTopBar] (`Ctrl+K`, text
/// scale menu, and icon action buttons).
class DesktopCommandTriggerButton extends StatelessWidget {
  const DesktopCommandTriggerButton({
    super.key,
    required this.onTap,
    this.compact = false,
  });

  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final DesktopDesignSystem ds = DesktopDesignSystem.of(context);

    if (compact) {
      return IconButton(
        tooltip: 'لوحة الأوامر السريعة (\u2066Ctrl+K\u2069)',
        onPressed: onTap,
        style: IconButton.styleFrom(
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: EdgeInsets.zero,
          minimumSize: const Size(30, 30),
          maximumSize: const Size(30, 30),
        ),
        icon: AppIcons.build(
          AppIcons.search,
          size: 17,
          color: tokens.textSecondary,
        ),
      );
    }

    return Tooltip(
      message: 'لوحة الأوامر السريعة (\u2066Ctrl+K\u2069)',
      child: Material(
        color: tokens.surfaceElevated,
        borderRadius: BorderRadius.circular(ds.controlRadius),
        child: InkWell(
          onTap: onTap,
          hoverColor: tokens.surfaceHover,
          borderRadius: BorderRadius.circular(ds.controlRadius),
          child: Container(
            height: ds.controlHeight - 4,
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(ds.controlRadius),
              border: Border.all(color: tokens.borderSubtle),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                AppIcons.build(
                  AppIcons.search,
                  size: 14,
                  color: tokens.textSecondary,
                ),
                const SizedBox(width: 4),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    'Ctrl+K',
                    style: AppTypography.tabular(
                      Theme.of(context).textTheme.labelSmall ??
                          const TextStyle(fontSize: 10.5),
                    ).copyWith(color: tokens.textSecondary),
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

class DesktopScaleMenuButton extends StatelessWidget {
  const DesktopScaleMenuButton({
    super.key,
    required this.currentScale,
    required this.onSelect,
  });

  final double currentScale;
  final ValueChanged<double> onSelect;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final DesktopDesignSystem ds = DesktopDesignSystem.of(context);

    return PopupMenuButton<double>(
      tooltip: 'حجم الخط (\u206680%–120%\u2069)',
      color: tokens.surfaceElevated,
      initialValue: currentScale,
      onSelected: onSelect,
      itemBuilder: (BuildContext context) => AppTypography.supportedScales
          .map(
            (double scale) => PopupMenuItem<double>(
              value: scale,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  AppTypography.formatScalePercent(scale),
                  style: AppTypography.tabular(
                    Theme.of(context).textTheme.bodyMedium ??
                        const TextStyle(fontSize: 13),
                  ).copyWith(
                    color: (scale - currentScale).abs() < 0.01
                        ? tokens.accent
                        : tokens.textPrimary,
                    fontWeight: (scale - currentScale).abs() < 0.01
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
              ),
            ),
          )
          .toList(growable: false),
      child: Container(
        height: ds.controlHeight - 4,
        padding: const EdgeInsetsDirectional.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: tokens.surfaceElevated,
          borderRadius: BorderRadius.circular(ds.controlRadius),
          border: Border.all(color: tokens.borderSubtle),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            AppIcons.build(
              AppIcons.textScale,
              size: 14,
              color: tokens.textSecondary,
            ),
            const SizedBox(width: 3),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                AppTypography.formatScalePercent(currentScale),
                style: AppTypography.tabular(
                  Theme.of(context).textTheme.labelSmall ??
                      const TextStyle(fontSize: 10.5),
                ).copyWith(color: tokens.textPrimary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DesktopToolIconButton extends StatelessWidget {
  const DesktopToolIconButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final AppIcon icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: EdgeInsets.zero,
        minimumSize: const Size(30, 30),
        maximumSize: const Size(30, 30),
      ),
      icon: AppIcons.build(icon, size: 17, color: tokens.textSecondary),
    );
  }
}
