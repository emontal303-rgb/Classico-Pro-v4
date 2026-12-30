import 'package:classico_pro/core/theme/app_theme_builder.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:flutter/material.dart';

/// Mobile-only design tokens tuned for one-handed touch ergonomics
/// (`>= 48–56dp` targets, spacious `14–16px` card radii).
@immutable
class MobileDesignSystem extends ThemeExtension<MobileDesignSystem> {
  const MobileDesignSystem({
    required this.appBarHeight,
    required this.bottomNavHeight,
    required this.minTouchTarget,
    required this.primaryActionHeight,
    required this.controlRadius,
    required this.cardRadius,
    required this.screenPadding,
    required this.cardPadding,
    required this.sectionGap,
  });

  final double appBarHeight;
  final double bottomNavHeight;
  final double minTouchTarget;
  final double primaryActionHeight;
  final double controlRadius;
  final double cardRadius;
  final double screenPadding;
  final double cardPadding;
  final double sectionGap;

  static const MobileDesignSystem standard = MobileDesignSystem(
    appBarHeight: 58,
    bottomNavHeight: 70,
    minTouchTarget: 48,
    primaryActionHeight: 52,
    controlRadius: 12,
    cardRadius: 16,
    screenPadding: 14,
    cardPadding: 16,
    sectionGap: 14,
  );

  static MobileDesignSystem of(BuildContext context) {
    return Theme.of(context).extension<MobileDesignSystem>() ?? standard;
  }

  static ThemeData buildTheme(AppTokens tokens) {
    final ThemeData base = buildAppTheme(
      tokens: tokens,
      controlRadius: standard.controlRadius,
      cardRadius: standard.cardRadius,
      minButtonHeight: standard.minTouchTarget,
      typographyScale: 1.0,
      visualDensity: VisualDensity.standard,
      platformExtension: standard,
    );

    return base.copyWith(
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: tokens.surfaceHeader,
        indicatorColor: tokens.accentSoft,
        elevation: 0,
        height: standard.bottomNavHeight,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
          final bool selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected
                ? (tokens.isDark ? tokens.accent : tokens.accentStrong)
                : tokens.textSecondary,
            size: 22,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (Set<WidgetState> states) {
            final bool selected = states.contains(WidgetState.selected);
            return TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 11.5,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected
                  ? (tokens.isDark ? tokens.accent : tokens.accentStrong)
                  : tokens.textSecondary,
            );
          },
        ),
      ),
    );
  }

  @override
  MobileDesignSystem copyWith({
    double? appBarHeight,
    double? bottomNavHeight,
    double? minTouchTarget,
    double? primaryActionHeight,
    double? controlRadius,
    double? cardRadius,
    double? screenPadding,
    double? cardPadding,
    double? sectionGap,
  }) {
    return MobileDesignSystem(
      appBarHeight: appBarHeight ?? this.appBarHeight,
      bottomNavHeight: bottomNavHeight ?? this.bottomNavHeight,
      minTouchTarget: minTouchTarget ?? this.minTouchTarget,
      primaryActionHeight: primaryActionHeight ?? this.primaryActionHeight,
      controlRadius: controlRadius ?? this.controlRadius,
      cardRadius: cardRadius ?? this.cardRadius,
      screenPadding: screenPadding ?? this.screenPadding,
      cardPadding: cardPadding ?? this.cardPadding,
      sectionGap: sectionGap ?? this.sectionGap,
    );
  }

  @override
  MobileDesignSystem lerp(
    covariant ThemeExtension<MobileDesignSystem>? other,
    double t,
  ) {
    if (other is! MobileDesignSystem) {
      return this;
    }
    return t < 0.5 ? this : other;
  }
}
