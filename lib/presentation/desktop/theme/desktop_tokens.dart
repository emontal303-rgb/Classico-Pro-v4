import 'package:classico_pro/core/theme/app_theme_builder.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:flutter/material.dart';

/// Desktop-only design tokens tuned for mouse precision and high information
/// density (`36–40px` rows/controls, crisp `8–10px` radii).
@immutable
class DesktopDesignSystem extends ThemeExtension<DesktopDesignSystem> {
  const DesktopDesignSystem({
    required this.topBarHeight,
    required this.statusBarHeight,
    required this.controlHeight,
    required this.tableRowHeight,
    required this.controlRadius,
    required this.cardRadius,
    required this.panelPadding,
    required this.sectionGap,
    required this.dialogMaxWidth,
    required this.paletteMaxWidth,
  });

  final double topBarHeight;
  final double statusBarHeight;
  final double controlHeight;
  final double tableRowHeight;
  final double controlRadius;
  final double cardRadius;
  final double panelPadding;
  final double sectionGap;
  final double dialogMaxWidth;
  final double paletteMaxWidth;

  static const DesktopDesignSystem standard = DesktopDesignSystem(
    topBarHeight: 60,
    statusBarHeight: 30,
    controlHeight: 36,
    tableRowHeight: 40,
    controlRadius: 8,
    cardRadius: 10,
    panelPadding: 16,
    sectionGap: 14,
    dialogMaxWidth: 460,
    paletteMaxWidth: 560,
  );

  static DesktopDesignSystem of(BuildContext context) {
    return Theme.of(context).extension<DesktopDesignSystem>() ?? standard;
  }

  static ThemeData buildTheme(AppTokens tokens) {
    return buildAppTheme(
      tokens: tokens,
      controlRadius: standard.controlRadius,
      cardRadius: standard.cardRadius,
      minButtonHeight: standard.controlHeight,
      typographyScale: 0.96,
      visualDensity: VisualDensity.compact,
      platformExtension: standard,
    );
  }

  @override
  DesktopDesignSystem copyWith({
    double? topBarHeight,
    double? statusBarHeight,
    double? controlHeight,
    double? tableRowHeight,
    double? controlRadius,
    double? cardRadius,
    double? panelPadding,
    double? sectionGap,
    double? dialogMaxWidth,
    double? paletteMaxWidth,
  }) {
    return DesktopDesignSystem(
      topBarHeight: topBarHeight ?? this.topBarHeight,
      statusBarHeight: statusBarHeight ?? this.statusBarHeight,
      controlHeight: controlHeight ?? this.controlHeight,
      tableRowHeight: tableRowHeight ?? this.tableRowHeight,
      controlRadius: controlRadius ?? this.controlRadius,
      cardRadius: cardRadius ?? this.cardRadius,
      panelPadding: panelPadding ?? this.panelPadding,
      sectionGap: sectionGap ?? this.sectionGap,
      dialogMaxWidth: dialogMaxWidth ?? this.dialogMaxWidth,
      paletteMaxWidth: paletteMaxWidth ?? this.paletteMaxWidth,
    );
  }

  @override
  DesktopDesignSystem lerp(
    covariant ThemeExtension<DesktopDesignSystem>? other,
    double t,
  ) {
    if (other is! DesktopDesignSystem) {
      return this;
    }
    return t < 0.5 ? this : other;
  }
}
