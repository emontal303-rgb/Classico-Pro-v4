import 'dart:async';
import 'dart:io';

/// Clean cross-platform app restart helper invoked after factory reset or
/// backup restore/import so all in-memory Riverpod/Drift state reloads fresh.
abstract final class AppRestartService {
  static bool _restartScheduled = false;

  /// Waits [delay] so the user can read the status toast/summary, then:
  /// - On Windows: spawns a detached copy of the current executable and exits.
  /// - In automated tests (`FLUTTER_TEST`): no-op so the test runner stays alive.
  /// - On other platforms (e.g. Android): executes [onSoftReset] if provided.
  static void scheduleRestart({
    Duration delay = const Duration(milliseconds: 1800),
    Future<void> Function()? onSoftReset,
  }) {
    if (_restartScheduled) return;
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    _restartScheduled = true;

    unawaited(
      Future<void>.delayed(delay, () async {
        try {
          if (Platform.isWindows) {
            final String exe = Platform.resolvedExecutable;
            await Process.start(
              exe,
              const <String>[],
              mode: ProcessStartMode.detached,
            );
            exit(0);
          }
          if (onSoftReset != null) {
            await onSoftReset();
          }
        } on Object {
          // Never crash if OS blocks relaunch.
        } finally {
          _restartScheduled = false;
        }
      }),
    );
  }
}