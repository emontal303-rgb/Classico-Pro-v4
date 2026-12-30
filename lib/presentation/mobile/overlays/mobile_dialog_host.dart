import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/ui_services/autocomplete_controller.dart';
import 'package:classico_pro/core/ui_services/queued_dialog_service.dart';
import 'package:classico_pro/presentation/mobile/theme/mobile_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Touch-first bottom-sheet host rendering the head of [queuedDialogProvider]
/// with full keyboard `viewInsets` safety and Android Back button interception.
class MobileDialogHost extends ConsumerStatefulWidget {
  const MobileDialogHost({super.key});

  @override
  ConsumerState<MobileDialogHost> createState() => _MobileDialogHostState();
}

class _MobileDialogHostState extends ConsumerState<MobileDialogHost>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Future<bool> didPopRoute() async {
    final DialogRequest? active = ref.read(queuedDialogProvider);
    if (active == null) {
      return false;
    }
    if (active.barrierDismissible) {
      ref.read(queuedDialogProvider.notifier).dismissActive();
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final DialogRequest? request = ref.watch(queuedDialogProvider);
    if (request == null) {
      return const SizedBox.shrink();
    }

    final AppTokens tokens = AppTokens.of(context);
    final double keyboardInset = MediaQuery.of(context).viewInsets.bottom;

    return Positioned.fill(
      child: FocusScope(
        autofocus: true,
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: request.barrierDismissible
                    ? () => ref
                          .read(queuedDialogProvider.notifier)
                          .dismissActive()
                    : null,
                child: ColoredBox(
                  color: tokens.scrim,
                  child: const SizedBox.expand(),
                ),
              ),
            ),
            Align(
              alignment: AlignmentDirectional.bottomCenter,
              child: Padding(
                padding: EdgeInsetsDirectional.only(bottom: keyboardInset),
                child: _MobileDialogSheet(
                  key: ValueKey<String>(request.id),
                  request: request,
                  onCancel: () =>
                      ref.read(queuedDialogProvider.notifier).dismissActive(),
                  onConfirm: (Object? value) => ref
                      .read(queuedDialogProvider.notifier)
                      .resolveActive(value),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MobileDialogSheet extends StatefulWidget {
  const _MobileDialogSheet({
    super.key,
    required this.request,
    required this.onCancel,
    required this.onConfirm,
  });

  final DialogRequest request;
  final VoidCallback onCancel;
  final ValueChanged<Object?> onConfirm;

  @override
  State<_MobileDialogSheet> createState() => _MobileDialogSheetState();
}

class _MobileDialogSheetState extends State<_MobileDialogSheet> {
  late final TextEditingController _textController;
  late final AutocompleteSuggestionController _suggestions;
  String? _errorText;
  List<String> _filtered = const <String>[];

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(text: widget.request.initialValue);
    _suggestions = AutocompleteSuggestionController(
      initialItems: widget.request.suggestions,
      onIgnoredChanged: widget.request.onIgnoreSuggestion,
    );
    _filtered = _suggestions.filter(_textController.text);
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  void _submit() {
    if (widget.request.kind == DialogKind.prompt) {
      final String value = _textController.text.trim();
      final String? validationError = widget.request.validator?.call(value);
      if (validationError != null) {
        setState(() => _errorText = validationError);
        return;
      }
      widget.onConfirm(value);
      return;
    }
    if (widget.request.kind == DialogKind.confirm) {
      widget.onConfirm(true);
      return;
    }
    widget.onConfirm(null);
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final MobileDesignSystem ms = MobileDesignSystem.of(context);
    final (Color toneColor, IconData toneIcon) = switch (widget.request.tone) {
      DialogTone.danger => (tokens.danger, AppIcons.warning),
      DialogTone.warning => (tokens.warning, AppIcons.warning),
      DialogTone.success => (tokens.success, AppIcons.success),
      DialogTone.info => (tokens.info, AppIcons.info),
    };

    return Material(
      color: tokens.surface,
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(ms.cardRadius + 4),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsetsDirectional.all(ms.cardPadding + 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsetsDirectional.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: tokens.borderStrong,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: <Widget>[
                  AppIcons.build(toneIcon, size: 24, color: toneColor),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.request.title,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                widget.request.message,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: tokens.textSecondary,
                ),
              ),
              if (widget.request.kind == DialogKind.prompt) ...<Widget>[
                const SizedBox(height: 14),
                TextField(
                  controller: _textController,
                  autofocus: true,
                  onSubmitted: (_) => _submit(),
                  onChanged: (String value) {
                    setState(() {
                      _errorText = null;
                      _filtered = _suggestions.filter(value);
                    });
                  },
                  decoration: InputDecoration(
                    hintText: widget.request.hintText,
                    errorText: _errorText,
                  ),
                ),
                if (_filtered.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _filtered
                        .map(
                          (String item) => InputChip(
                            label: Text(item),
                            backgroundColor: tokens.surfaceElevated,
                            side: BorderSide(color: tokens.borderSubtle),
                            onPressed: () {
                              _textController.text = item;
                              _textController.selection =
                                  TextSelection.collapsed(offset: item.length);
                              setState(() {
                                _errorText = null;
                                _filtered = const <String>[];
                              });
                            },
                            onDeleted: widget.request.onIgnoreSuggestion == null
                                ? null
                                : () {
                                    setState(() {
                                      _suggestions.ignoreSuggestion(item);
                                      _filtered = _suggestions.filter(
                                        _textController.text,
                                      );
                                    });
                                  },
                            deleteButtonTooltipMessage: 'تجاهل المقترح',
                          ),
                        )
                        .toList(growable: false),
                  ),
                ],
              ],
              const SizedBox(height: 18),
              Row(
                children: <Widget>[
                  if (widget.request.kind != DialogKind.alert) ...<Widget>[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: widget.onCancel,
                        child: Text(widget.request.cancelLabel),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: FilledButton(
                      onPressed: _submit,
                      style: widget.request.tone == DialogTone.danger
                          ? FilledButton.styleFrom(
                              backgroundColor: tokens.danger,
                              foregroundColor: Theme.of(
                                context,
                              ).colorScheme.onError,
                            )
                          : null,
                      child: Text(widget.request.confirmLabel),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    )
        .animate()
        .fadeIn(duration: const Duration(milliseconds: 160))
        .slideY(begin: 0.12, end: 0, curve: Curves.easeOutCubic);
  }
}
