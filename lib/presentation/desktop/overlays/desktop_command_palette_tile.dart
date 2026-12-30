import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:flutter/material.dart';

/// Pure action item model rendered by [DesktopCommandPaletteTile].
class DesktopPaletteAction {
  const DesktopPaletteAction({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.trailingLabel,
    required this.onSelect,
  });

  final String title;
  final String subtitle;
  final AppIcon icon;
  final String trailingLabel;
  final VoidCallback onSelect;
}

/// Single selectable row inside the Desktop `Ctrl+K` Command Palette.
class DesktopCommandPaletteTile extends StatelessWidget {
  const DesktopCommandPaletteTile({
    super.key,
    required this.action,
    required this.isSelected,
  });

  final DesktopPaletteAction action;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final Color activeAccent = tokens.isDark
        ? tokens.accent
        : tokens.accentStrong;

    return ListTile(
      dense: true,
      selected: isSelected,
      selectedTileColor: tokens.accentSoft,
      hoverColor: tokens.surfaceHover,
      onTap: action.onSelect,
      leading: AppIcons.build(
        action.icon,
        size: 18,
        color: isSelected ? activeAccent : tokens.textSecondary,
      ),
      title: Text(action.title, style: Theme.of(context).textTheme.titleSmall),
      subtitle: Text(
        action.subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodySmall,
      ),
      trailing: Container(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: 8,
          vertical: 3,
        ),
        decoration: BoxDecoration(
          color: tokens.surfaceElevated,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: tokens.borderSubtle),
        ),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Text(
            action.trailingLabel,
            style: AppTypography.tabular(
              Theme.of(context).textTheme.labelSmall ??
                  const TextStyle(fontSize: 11),
            ),
          ),
        ),
      ),
    );
  }
}
