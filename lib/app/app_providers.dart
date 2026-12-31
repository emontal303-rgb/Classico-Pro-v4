import 'package:classico_pro/core/diagnostics/rotating_logger.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shared application logger provider overridden in `main()` after early boot.
final Provider<RotatingLogger> loggerProvider = Provider<RotatingLogger>(
  (Ref ref) => RotatingLogger(),
);

/// Active theme mode (`Dark` default matching Gaming Lounge identity).
class AppThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.dark;

  void toggle() {
    state = state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
  }

  void setMode(ThemeMode mode) {
    state = mode;
  }
}

final NotifierProvider<AppThemeModeController, ThemeMode> themeModeProvider =
    NotifierProvider<AppThemeModeController, ThemeMode>(
      AppThemeModeController.new,
    );

/// Global text scaler bounded strictly to `80%–120%`.
class AppTextScaleController extends Notifier<double> {
  @override
  double build() => AppTypography.defaultTextScale;

  void setScale(double scale) {
    state = AppTypography.clampScale(scale);
  }

  void stepUp() {
    final int idx = _nearestIndex(state);
    if (idx < AppTypography.supportedScales.length - 1) {
      state = AppTypography.supportedScales[idx + 1];
    }
  }

  void stepDown() {
    final int idx = _nearestIndex(state);
    if (idx > 0) {
      state = AppTypography.supportedScales[idx - 1];
    }
  }

  int _nearestIndex(double value) {
    var bestIndex = 2;
    var bestDiff = double.infinity;
    for (var i = 0; i < AppTypography.supportedScales.length; i++) {
      final double diff = (AppTypography.supportedScales[i] - value).abs();
      if (diff < bestDiff) {
        bestDiff = diff;
        bestIndex = i;
      }
    }
    return bestIndex;
  }
}

final NotifierProvider<AppTextScaleController, double> textScaleProvider =
    NotifierProvider<AppTextScaleController, double>(
      AppTextScaleController.new,
    );

/// Active command palette visibility on Desktop (`Ctrl+K`).
class CommandPaletteVisibilityController extends Notifier<bool> {
  @override
  bool build() => false;

  void open() => state = true;

  void close() => state = false;

  void toggle() => state = !state;
}

final NotifierProvider<CommandPaletteVisibilityController, bool>
commandPaletteOpenProvider =
    NotifierProvider<CommandPaletteVisibilityController, bool>(
      CommandPaletteVisibilityController.new,
    );

/// Monotonic counter incremented when the user presses refresh in the shell.
class ShellRefreshCounterController extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state = state + 1;
}

final NotifierProvider<ShellRefreshCounterController, int>
shellRefreshProvider =
    NotifierProvider<ShellRefreshCounterController, int>(
      ShellRefreshCounterController.new,
    );

/// One-shot requested tab name inside `DesktopSettingsView` (e.g., `'journal'`
/// when the user presses `F9` or picks اليومية from the Command Palette).
class RequestedSettingsTabController extends Notifier<String?> {
  @override
  String? build() => null;

  void request(String tabName) => state = tabName;

  void clear() => state = null;
}

final NotifierProvider<RequestedSettingsTabController, String?>
requestedSettingsTabProvider =
    NotifierProvider<RequestedSettingsTabController, String?>(
      RequestedSettingsTabController.new,
    );
