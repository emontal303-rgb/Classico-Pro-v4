import 'dart:async';
import 'dart:collection';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

enum DialogKind { alert, confirm, prompt }

enum DialogTone { info, warning, danger, success }

/// Serialized dialog request managed by [QueuedDialogController].
class DialogRequest {
  const DialogRequest({
    required this.id,
    required this.kind,
    required this.title,
    required this.message,
    this.tone = DialogTone.info,
    this.confirmLabel = 'تأكيد',
    this.cancelLabel = 'إلغاء',
    this.initialValue = '',
    this.hintText,
    this.suggestions = const <String>[],
    this.onIgnoreSuggestion,
    this.validator,
    this.barrierDismissible = true,
  });

  final String id;
  final DialogKind kind;
  final String title;
  final String message;
  final DialogTone tone;
  final String confirmLabel;
  final String cancelLabel;
  final String initialValue;
  final String? hintText;
  final List<String> suggestions;
  final void Function(String suggestion, bool isIgnored)? onIgnoreSuggestion;
  final String? Function(String value)? validator;
  final bool barrierDismissible;
}

class _QueuedDialogEntry {
  _QueuedDialogEntry({required this.request, required this.completer});

  final DialogRequest request;
  final Completer<Object?> completer;
}

/// FIFO queued dialog controller preventing concurrent dialogs from clobbering
/// each other (fixing the legacy `uiStore` single-dialog race bug).
class QueuedDialogController extends Notifier<DialogRequest?> {
  static const Uuid _uuid = Uuid();
  final Queue<_QueuedDialogEntry> _queue = Queue<_QueuedDialogEntry>();
  _QueuedDialogEntry? _active;

  int get pendingCount => _queue.length;

  @override
  DialogRequest? build() {
    ref.onDispose(_cancelAll);
    return null;
  }

  Future<void> showAlert({
    required String title,
    required String message,
    DialogTone tone = DialogTone.info,
    String confirmLabel = 'حسناً',
  }) async {
    await _enqueue(
      DialogRequest(
        id: _uuid.v4(),
        kind: DialogKind.alert,
        title: title,
        message: message,
        tone: tone,
        confirmLabel: confirmLabel,
      ),
    );
  }

  Future<bool> showConfirm({
    required String title,
    required String message,
    DialogTone tone = DialogTone.warning,
    String confirmLabel = 'تأكيد',
    String cancelLabel = 'إلغاء',
    bool barrierDismissible = true,
  }) async {
    final Object? result = await _enqueue(
      DialogRequest(
        id: _uuid.v4(),
        kind: DialogKind.confirm,
        title: title,
        message: message,
        tone: tone,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
        barrierDismissible: barrierDismissible,
      ),
    );
    return result == true;
  }

  Future<String?> showPrompt({
    required String title,
    required String message,
    String initialValue = '',
    String? hintText,
    String confirmLabel = 'حفظ',
    String cancelLabel = 'إلغاء',
    List<String> suggestions = const <String>[],
    void Function(String suggestion, bool isIgnored)? onIgnoreSuggestion,
    String? Function(String value)? validator,
    bool barrierDismissible = true,
  }) async {
    final Object? result = await _enqueue(
      DialogRequest(
        id: _uuid.v4(),
        kind: DialogKind.prompt,
        title: title,
        message: message,
        initialValue: initialValue,
        hintText: hintText,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
        suggestions: suggestions,
        onIgnoreSuggestion: onIgnoreSuggestion,
        validator: validator,
        barrierDismissible: barrierDismissible,
      ),
    );
    return result is String ? result : null;
  }

  /// Resolves the currently active dialog and promotes the next queued entry.
  void resolveActive([Object? result]) {
    final _QueuedDialogEntry? current = _active;
    if (current == null) {
      return;
    }
    _active = null;
    if (!current.completer.isCompleted) {
      current.completer.complete(result);
    }
    _showNext();
  }

  /// Dismisses the active dialog as cancelled (`false` / `null`).
  void dismissActive() {
    final _QueuedDialogEntry? current = _active;
    if (current == null) {
      return;
    }
    final Object? fallback = switch (current.request.kind) {
      DialogKind.alert => null,
      DialogKind.confirm => false,
      DialogKind.prompt => null,
    };
    resolveActive(fallback);
  }

  Future<Object?> _enqueue(DialogRequest request) {
    final Completer<Object?> completer = Completer<Object?>();
    _queue.addLast(_QueuedDialogEntry(request: request, completer: completer));
    if (_active == null) {
      _showNext();
    }
    return completer.future;
  }

  void _showNext() {
    if (_queue.isEmpty) {
      state = null;
      return;
    }
    _active = _queue.removeFirst();
    state = _active?.request;
  }

  void _cancelAll() {
    final _QueuedDialogEntry? current = _active;
    _active = null;
    if (current != null && !current.completer.isCompleted) {
      current.completer.complete(null);
    }
    while (_queue.isNotEmpty) {
      final _QueuedDialogEntry entry = _queue.removeFirst();
      if (!entry.completer.isCompleted) {
        entry.completer.complete(null);
      }
    }
  }
}

final NotifierProvider<QueuedDialogController, DialogRequest?>
queuedDialogProvider =
    NotifierProvider<QueuedDialogController, DialogRequest?>(
      QueuedDialogController.new,
    );
