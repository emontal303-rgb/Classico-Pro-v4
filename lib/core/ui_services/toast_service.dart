import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

enum ToastSeverity { info, success, warning, error }

/// Immutable toast notification with a UUID v4 identifier so rapid bursts
/// never collide (fixing the legacy `Date.now()` ID collision bug).
class AppToast {
  const AppToast({
    required this.id,
    required this.message,
    required this.severity,
    required this.createdAt,
    this.title,
    this.duration = const Duration(seconds: 4),
  });

  final String id;
  final String? title;
  final String message;
  final ToastSeverity severity;
  final DateTime createdAt;
  final Duration duration;
}

/// Centralized Riverpod v3 toast queue with automatic timer cleanup.
class ToastController extends Notifier<List<AppToast>> {
  static const Uuid _uuid = Uuid();
  static const int maxVisibleToasts = 4;

  final Map<String, Timer> _timers = <String, Timer>{};

  @override
  List<AppToast> build() {
    ref.onDispose(_cancelAllTimers);
    return const <AppToast>[];
  }

  /// Enqueues a toast and returns its unique UUID v4 id.
  String show({
    required String message,
    String? title,
    ToastSeverity severity = ToastSeverity.info,
    Duration duration = const Duration(seconds: 4),
  }) {
    final String id = _uuid.v4();
    final AppToast toast = AppToast(
      id: id,
      title: title,
      message: message,
      severity: severity,
      createdAt: DateTime.now().toUtc(),
      duration: duration,
    );

    final List<AppToast> next = <AppToast>[...state, toast];
    while (next.length > maxVisibleToasts) {
      final AppToast removed = next.removeAt(0);
      _timers.remove(removed.id)?.cancel();
    }
    state = List<AppToast>.unmodifiable(next);

    if (duration > Duration.zero) {
      _timers[id] = Timer(duration, () => dismiss(id));
    }
    return id;
  }

  String info(String message, {String? title}) =>
      show(message: message, title: title, severity: ToastSeverity.info);

  String success(String message, {String? title}) =>
      show(message: message, title: title, severity: ToastSeverity.success);

  String warning(String message, {String? title}) =>
      show(message: message, title: title, severity: ToastSeverity.warning);

  String error(String message, {String? title}) => show(
    message: message,
    title: title,
    severity: ToastSeverity.error,
    duration: const Duration(seconds: 6),
  );

  void dismiss(String id) {
    _timers.remove(id)?.cancel();
    if (state.every((AppToast t) => t.id != id)) {
      return;
    }
    state = List<AppToast>.unmodifiable(
      state.where((AppToast t) => t.id != id),
    );
  }

  void clearAll() {
    _cancelAllTimers();
    state = const <AppToast>[];
  }

  void _cancelAllTimers() {
    for (final Timer timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
  }
}

final NotifierProvider<ToastController, List<AppToast>> toastProvider =
    NotifierProvider<ToastController, List<AppToast>>(ToastController.new);
