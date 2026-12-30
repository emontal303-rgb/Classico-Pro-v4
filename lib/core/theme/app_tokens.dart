import 'package:flutter/material.dart';

/// Semantic color and surface tokens shared across Dark and Light themes.
///
/// Screens and widgets must read colors from [AppTokens.of] or `ColorScheme`
/// instead of hardcoding `Colors.white` / `Colors.black` inline.
@immutable
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens({
    required this.brightness,
    required this.canvas,
    required this.surface,
    required this.surfaceElevated,
    required this.surfaceHeader,
    required this.surfaceHover,
    required this.accent,
    required this.accentStrong,
    required this.accentSoft,
    required this.onAccent,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.borderSubtle,
    required this.borderStrong,
    required this.success,
    required this.successSoft,
    required this.warning,
    required this.warningSoft,
    required this.danger,
    required this.dangerSoft,
    required this.info,
    required this.infoSoft,
    required this.purple,
    required this.purpleSoft,
    required this.scrim,
    required this.shadowSoft,
  });

  final Brightness brightness;
  final Color canvas;
  final Color surface;
  final Color surfaceElevated;
  final Color surfaceHeader;
  final Color surfaceHover;
  final Color accent;
  final Color accentStrong;
  final Color accentSoft;
  final Color onAccent;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color borderSubtle;
  final Color borderStrong;
  final Color success;
  final Color successSoft;
  final Color warning;
  final Color warningSoft;
  final Color danger;
  final Color dangerSoft;
  final Color info;
  final Color infoSoft;
  final Color purple;
  final Color purpleSoft;
  final Color scrim;
  final Color shadowSoft;

  bool get isDark => brightness == Brightness.dark;

  /// Gaming Lounge Dark — default theme matching `MASTER_PLAN.md §12`.
  static const AppTokens dark = AppTokens(
    brightness: Brightness.dark,
    canvas: Color(0xFF0B1120),
    surface: Color(0xFF111827),
    surfaceElevated: Color(0xFF1A2332),
    surfaceHeader: Color(0xFF151E2E),
    surfaceHover: Color(0xFF222E42),
    accent: Color(0xFF22D3EE),
    accentStrong: Color(0xFF06B6D4),
    accentSoft: Color(0x2406B6D4),
    onAccent: Color(0xFF04222A),
    textPrimary: Color(0xFFF8FAFC),
    textSecondary: Color(0xFF94A3B8),
    textMuted: Color(0xFF94A3B8),
    borderSubtle: Color(0x2994A3B8),
    borderStrong: Color(0x4794A3B8),
    success: Color(0xFF34D399),
    successSoft: Color(0x2410B981),
    warning: Color(0xFFFBBF24),
    warningSoft: Color(0x26F59E0B),
    danger: Color(0xFFF87171),
    dangerSoft: Color(0x26EF4444),
    info: Color(0xFF38BDF8),
    infoSoft: Color(0x2438BDF8),
    purple: Color(0xFFA78BFA),
    purpleSoft: Color(0x268B5CF6),
    scrim: Color(0xB3020617),
    shadowSoft: Color(0x52020617),
  );

  /// Daylight Studio Light — high-contrast WCAG AA light theme.
  static const AppTokens light = AppTokens(
    brightness: Brightness.light,
    canvas: Color(0xFFF1F5F9),
    surface: Color(0xFFFFFFFF),
    surfaceElevated: Color(0xFFF8FAFC),
    surfaceHeader: Color(0xFFE2E8F0),
    surfaceHover: Color(0xFFEFF4F9),
    accent: Color(0xFF0E7490),
    accentStrong: Color(0xFF155E75),
    accentSoft: Color(0x1A0E7490),
    onAccent: Color(0xFFFFFFFF),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF334155),
    textMuted: Color(0xFF475569),
    borderSubtle: Color(0x1A0F172A),
    borderStrong: Color(0x330F172A),
    success: Color(0xFF065F46),
    successSoft: Color(0x1A065F46),
    warning: Color(0xFF92400E),
    warningSoft: Color(0x1A92400E),
    danger: Color(0xFFB91C1C),
    dangerSoft: Color(0x1AB91C1C),
    info: Color(0xFF0369A1),
    infoSoft: Color(0x1A0369A1),
    purple: Color(0xFF5B21B6),
    purpleSoft: Color(0x1A5B21B6),
    scrim: Color(0x800F172A),
    shadowSoft: Color(0x0F0F172A),
  );

  /// Convenience accessor returning the active theme's [AppTokens].
  static AppTokens of(BuildContext context) {
    final AppTokens? tokens = Theme.of(context).extension<AppTokens>();
    assert(tokens != null, 'AppTokens ThemeExtension missing from ThemeData.');
    if (tokens != null) {
      return tokens;
    }
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }

  ColorScheme toColorScheme() {
    return ColorScheme(
      brightness: brightness,
      primary: accent,
      onPrimary: onAccent,
      primaryContainer: accentSoft,
      onPrimaryContainer: isDark ? accent : accentStrong,
      secondary: purple,
      onSecondary: isDark ? const Color(0xFF1E103D) : const Color(0xFFFFFFFF),
      secondaryContainer: purpleSoft,
      onSecondaryContainer: isDark ? textPrimary : purple,
      tertiary: success,
      onTertiary: isDark ? const Color(0xFF032318) : const Color(0xFFFFFFFF),
      error: danger,
      onError: isDark ? const Color(0xFF2A0808) : const Color(0xFFFFFFFF),
      errorContainer: dangerSoft,
      onErrorContainer: danger,
      surface: surface,
      onSurface: textPrimary,
      surfaceContainerLowest: canvas,
      surfaceContainerLow: surface,
      surfaceContainer: surfaceElevated,
      surfaceContainerHigh: surfaceHeader,
      surfaceContainerHighest: surfaceHover,
      onSurfaceVariant: textSecondary,
      outline: borderStrong,
      outlineVariant: borderSubtle,
      shadow: shadowSoft,
      scrim: scrim,
      inverseSurface: isDark ? light.surface : dark.surface,
      onInverseSurface: isDark ? light.textPrimary : dark.textPrimary,
      inversePrimary: isDark ? light.accent : dark.accent,
    );
  }

  @override
  AppTokens copyWith({
    Brightness? brightness,
    Color? canvas,
    Color? surface,
    Color? surfaceElevated,
    Color? surfaceHeader,
    Color? surfaceHover,
    Color? accent,
    Color? accentStrong,
    Color? accentSoft,
    Color? onAccent,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? borderSubtle,
    Color? borderStrong,
    Color? success,
    Color? successSoft,
    Color? warning,
    Color? warningSoft,
    Color? danger,
    Color? dangerSoft,
    Color? info,
    Color? infoSoft,
    Color? purple,
    Color? purpleSoft,
    Color? scrim,
    Color? shadowSoft,
  }) {
    return AppTokens(
      brightness: brightness ?? this.brightness,
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      surfaceHeader: surfaceHeader ?? this.surfaceHeader,
      surfaceHover: surfaceHover ?? this.surfaceHover,
      accent: accent ?? this.accent,
      accentStrong: accentStrong ?? this.accentStrong,
      accentSoft: accentSoft ?? this.accentSoft,
      onAccent: onAccent ?? this.onAccent,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      borderStrong: borderStrong ?? this.borderStrong,
      success: success ?? this.success,
      successSoft: successSoft ?? this.successSoft,
      warning: warning ?? this.warning,
      warningSoft: warningSoft ?? this.warningSoft,
      danger: danger ?? this.danger,
      dangerSoft: dangerSoft ?? this.dangerSoft,
      info: info ?? this.info,
      infoSoft: infoSoft ?? this.infoSoft,
      purple: purple ?? this.purple,
      purpleSoft: purpleSoft ?? this.purpleSoft,
      scrim: scrim ?? this.scrim,
      shadowSoft: shadowSoft ?? this.shadowSoft,
    );
  }

  @override
  AppTokens lerp(covariant ThemeExtension<AppTokens>? other, double t) {
    if (other is! AppTokens) {
      return this;
    }
    return AppTokens(
      brightness: t < 0.5 ? brightness : other.brightness,
      canvas: Color.lerp(canvas, other.canvas, t) ?? canvas,
      surface: Color.lerp(surface, other.surface, t) ?? surface,
      surfaceElevated:
          Color.lerp(surfaceElevated, other.surfaceElevated, t) ??
          surfaceElevated,
      surfaceHeader:
          Color.lerp(surfaceHeader, other.surfaceHeader, t) ?? surfaceHeader,
      surfaceHover:
          Color.lerp(surfaceHover, other.surfaceHover, t) ?? surfaceHover,
      accent: Color.lerp(accent, other.accent, t) ?? accent,
      accentStrong:
          Color.lerp(accentStrong, other.accentStrong, t) ?? accentStrong,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t) ?? accentSoft,
      onAccent: Color.lerp(onAccent, other.onAccent, t) ?? onAccent,
      textPrimary:
          Color.lerp(textPrimary, other.textPrimary, t) ?? textPrimary,
      textSecondary:
          Color.lerp(textSecondary, other.textSecondary, t) ?? textSecondary,
      textMuted: Color.lerp(textMuted, other.textMuted, t) ?? textMuted,
      borderSubtle:
          Color.lerp(borderSubtle, other.borderSubtle, t) ?? borderSubtle,
      borderStrong:
          Color.lerp(borderStrong, other.borderStrong, t) ?? borderStrong,
      success: Color.lerp(success, other.success, t) ?? success,
      successSoft:
          Color.lerp(successSoft, other.successSoft, t) ?? successSoft,
      warning: Color.lerp(warning, other.warning, t) ?? warning,
      warningSoft:
          Color.lerp(warningSoft, other.warningSoft, t) ?? warningSoft,
      danger: Color.lerp(danger, other.danger, t) ?? danger,
      dangerSoft: Color.lerp(dangerSoft, other.dangerSoft, t) ?? dangerSoft,
      info: Color.lerp(info, other.info, t) ?? info,
      infoSoft: Color.lerp(infoSoft, other.infoSoft, t) ?? infoSoft,
      purple: Color.lerp(purple, other.purple, t) ?? purple,
      purpleSoft: Color.lerp(purpleSoft, other.purpleSoft, t) ?? purpleSoft,
      scrim: Color.lerp(scrim, other.scrim, t) ?? scrim,
      shadowSoft: Color.lerp(shadowSoft, other.shadowSoft, t) ?? shadowSoft,
    );
  }
}
