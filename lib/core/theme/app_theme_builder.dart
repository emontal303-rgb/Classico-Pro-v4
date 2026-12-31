import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:flutter/material.dart';

/// Builds a contrast-safe Material 3 [ThemeData] parameterized by platform
/// design tokens so desktop and mobile keep distinct densities and radii
/// without duplicating theme wiring.
ThemeData buildAppTheme({
  required AppTokens tokens,
  required double controlRadius,
  required double cardRadius,
  required double minButtonHeight,
  required double typographyScale,
  required VisualDensity visualDensity,
  ThemeExtension<dynamic>? platformExtension,
}) {
  final ColorScheme scheme = tokens.toColorScheme();
  final TextTheme textTheme = AppTypography.buildTextTheme(
    primaryColor: tokens.textPrimary,
    secondaryColor: tokens.textSecondary,
    baseScale: typographyScale,
  );
  final BorderRadius buttonShapeRadius = BorderRadius.circular(controlRadius);
  final BorderRadius cardShapeRadius = BorderRadius.circular(cardRadius);

  final List<ThemeExtension<dynamic>> extensions = <ThemeExtension<dynamic>>[
    tokens,
  ];
  if (platformExtension != null) {
    extensions.add(platformExtension);
  }

  return ThemeData(
    useMaterial3: true,
    brightness: tokens.brightness,
    fontFamily: AppTypography.fontFamily,
    colorScheme: scheme,
    scaffoldBackgroundColor: tokens.canvas,
    canvasColor: tokens.surface,
    dividerColor: tokens.borderSubtle,
    visualDensity: visualDensity,
    textTheme: textTheme,
    extensions: extensions,
    appBarTheme: AppBarTheme(
      backgroundColor: tokens.surfaceHeader,
      foregroundColor: tokens.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: textTheme.titleLarge,
      iconTheme: IconThemeData(color: tokens.textPrimary),
    ),
    cardTheme: CardThemeData(
      color: tokens.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: cardShapeRadius,
        side: BorderSide(color: tokens.borderSubtle),
      ),
    ),
    dividerTheme: DividerThemeData(
      color: tokens.borderSubtle,
      thickness: 1,
      space: 1,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: tokens.surfaceElevated,
      surfaceTintColor: Colors.transparent,
      elevation: 16,
      shadowColor: tokens.shadowSoft,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      actionsPadding: const EdgeInsetsDirectional.fromSTEB(24, 8, 24, 20),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(cardShapeRadius.topLeft.x + 6),
        side: BorderSide(color: tokens.borderStrong),
      ),
      titleTextStyle: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
      contentTextStyle: textTheme.bodyMedium,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: tokens.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: tokens.borderStrong,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(cardRadius + 4),
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: tokens.surfaceElevated,
      contentPadding: const EdgeInsetsDirectional.symmetric(
        horizontal: 14,
        vertical: 12,
      ),
      hintStyle: textTheme.bodyMedium?.copyWith(color: tokens.textMuted),
      labelStyle: textTheme.bodyMedium?.copyWith(color: tokens.textSecondary),
      enabledBorder: OutlineInputBorder(
        borderRadius: buttonShapeRadius,
        borderSide: BorderSide(color: tokens.borderSubtle),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: buttonShapeRadius,
        borderSide: BorderSide(color: tokens.accent, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: buttonShapeRadius,
        borderSide: BorderSide(color: tokens.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: buttonShapeRadius,
        borderSide: BorderSide(color: tokens.danger, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: tokens.accent,
        foregroundColor: tokens.onAccent,
        minimumSize: Size(64, minButtonHeight),
        shape: RoundedRectangleBorder(borderRadius: buttonShapeRadius),
        textStyle: textTheme.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: tokens.textPrimary,
        minimumSize: Size(64, minButtonHeight),
        side: BorderSide(color: tokens.borderStrong),
        shape: RoundedRectangleBorder(borderRadius: buttonShapeRadius),
        textStyle: textTheme.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: tokens.accent,
        minimumSize: Size(48, minButtonHeight),
        shape: RoundedRectangleBorder(borderRadius: buttonShapeRadius),
        textStyle: textTheme.labelLarge,
      ),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
        if (states.contains(WidgetState.hovered) ||
            states.contains(WidgetState.dragged)) {
          return tokens.borderStrong;
        }
        return tokens.borderSubtle;
      }),
      radius: const Radius.circular(6),
      thickness: const WidgetStatePropertyAll<double>(6),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: tokens.surfaceElevated,
      selectedColor: tokens.accentSoft,
      disabledColor: tokens.surfaceHeader,
      side: BorderSide(color: tokens.borderSubtle),
      checkmarkColor: tokens.isDark ? tokens.accent : tokens.accentStrong,
      labelStyle: textTheme.labelMedium?.copyWith(color: tokens.textPrimary),
      secondaryLabelStyle: textTheme.labelMedium?.copyWith(
        color: tokens.isDark ? tokens.accent : tokens.accentStrong,
        fontWeight: FontWeight.w700,
      ),
      shape: RoundedRectangleBorder(borderRadius: buttonShapeRadius),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: tokens.surfaceElevated,
      surfaceTintColor: Colors.transparent,
      textStyle: textTheme.bodyMedium?.copyWith(color: tokens.textPrimary),
      shape: RoundedRectangleBorder(
        borderRadius: buttonShapeRadius,
        side: BorderSide(color: tokens.borderStrong),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: tokens.surfaceHeader,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: tokens.borderStrong),
      ),
      textStyle: textTheme.labelSmall?.copyWith(color: tokens.textPrimary),
      waitDuration: const Duration(milliseconds: 350),
    ),
  );
}
