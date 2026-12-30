import 'dart:async';

import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/auth_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Quick cashier PIN handover modal opened from the Desktop top bar.
class DesktopPinSwitchDialog extends ConsumerStatefulWidget {
  const DesktopPinSwitchDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (BuildContext _) => const DesktopPinSwitchDialog(),
    );
  }

  @override
  ConsumerState<DesktopPinSwitchDialog> createState() =>
      _DesktopPinSwitchDialogState();
}

class _DesktopPinSwitchDialogState
    extends ConsumerState<DesktopPinSwitchDialog> {
  final TextEditingController _pinCtrl = TextEditingController();

  @override
  void dispose() {
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final bool ok = await ref
        .read(authProvider.notifier)
        .switchWithPin(_pinCtrl.text);
    if (!mounted) return;
    if (ok) {
      ref.read(toastProvider.notifier).success('تم تبديل الموظف بنجاح.');
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final AuthGateState auth = ref.watch(authProvider);

    return AlertDialog(
      backgroundColor: tokens.surface,
      title: Row(
        children: <Widget>[
          AppIcons.build(AppIcons.swapUser, size: 20, color: tokens.accent),
          const SizedBox(width: 8),
          const Text('تبديل الكاشير برمز PIN'),
        ],
      ),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TextField(
              controller: _pinCtrl,
              autofocus: true,
              obscureText: true,
              maxLength: 6,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              textDirection: TextDirection.ltr,
              style: AppTypography.tabular(
                Theme.of(context).textTheme.headlineSmall ??
                    const TextStyle(fontSize: 22),
              ),
              decoration: const InputDecoration(
                labelText: 'أدخل رمز PIN (4–6 أرقام)',
                counterText: '',
              ),
              onSubmitted: (_) => unawaited(_submit()),
            ),
            if (auth.errorMessage != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                auth.errorMessage!,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: tokens.danger),
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () {
            ref.read(authProvider.notifier).clearError();
            Navigator.of(context).pop();
          },
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: auth.isBusy ? null : () => unawaited(_submit()),
          child: const Text('تبديل'),
        ),
      ],
    );
  }
}
