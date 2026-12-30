import 'package:flutter/material.dart';

/// Shared offline `Cairo` typography helpers and safe text scaling bounds.
abstract final class AppTypography {
  static const String fontFamily = 'Cairo';

  static const double minTextScale = 0.80;
  static const double maxTextScale = 1.20;
  static const double defaultTextScale = 1.00;
  static const List<double> supportedScales = <double>[
    0.80,
    0.90,
    1.00,
    1.10,
    1.20,
  ];

  /// Clamps a user-selected font scale factor strictly to `80%–120%`.
  static double clampScale(double scale) {
    return scale.clamp(minTextScale, maxTextScale).toDouble();
  }

  /// Creates a safe linear [TextScaler] bounded to `80%–120%`.
  static TextScaler scalerFor(double scale) {
    return TextScaler.linear(clampScale(scale));
  }

  /// Applies `FontFeature.tabularFigures()` for prices, timers, and dates.
  static TextStyle tabular(TextStyle base) {
    return base.copyWith(
      fontFamily: fontFamily,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
  }

  /// Builds a semantic [TextTheme] using the bundled `Cairo` weights.
  static TextTheme buildTextTheme({
    required Color primaryColor,
    required Color secondaryColor,
    required double baseScale,
  }) {
    final double s = baseScale;
    TextStyle make(double size, FontWeight weight, Color color, double height) {
      return TextStyle(
        fontFamily: fontFamily,
        fontSize: size * s,
        fontWeight: weight,
        color: color,
        height: height,
      );
    }

    return TextTheme(
      displaySmall: make(28, FontWeight.w800, primaryColor, 1.25),
      headlineMedium: make(22, FontWeight.w800, primaryColor, 1.3),
      headlineSmall: make(19, FontWeight.w700, primaryColor, 1.3),
      titleLarge: make(17, FontWeight.w700, primaryColor, 1.35),
      titleMedium: make(15, FontWeight.w700, primaryColor, 1.35),
      titleSmall: make(13.5, FontWeight.w600, primaryColor, 1.35),
      bodyLarge: make(15, FontWeight.w400, primaryColor, 1.45),
      bodyMedium: make(13.5, FontWeight.w400, primaryColor, 1.45),
      bodySmall: make(12, FontWeight.w400, secondaryColor, 1.4),
      labelLarge: make(13.5, FontWeight.w700, primaryColor, 1.2),
      labelMedium: make(12, FontWeight.w600, secondaryColor, 1.2),
      labelSmall: make(11, FontWeight.w600, secondaryColor, 1.2),
    );
  }

  /// Formats a scale factor into a concise Arabic/numeric percentage label.
  static String formatScalePercent(double scale) {
    final int percent = (clampScale(scale) * 100).round();
    return '$percent%';
  }
}
