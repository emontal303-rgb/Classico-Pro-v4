import 'dart:async';

import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/operations/auth_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/mobile/theme/mobile_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Quick cashier PIN switch bottom sheet for Android.
class MobilePinSwitchSheet extends ConsumerStatefulWidget {
  const MobilePinSwitchSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext _) => const MobilePinSwitchSheet(),
    );
  }

  @override
  ConsumerState<MobilePinSwitchSheet> createState() =>
      _MobilePinSwitchSheetState();
}

class _MobilePinSwitchSheetState extends ConsumerState<MobilePinSwitchSheet> {
  final TextEditingController _pinCtrl = TextEditingController();

  @override
  void dispose() {
    _pinCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final MobileDesignSystem ms = MobileDesignSystem.of(context);
    final AuthGateState auth = ref.watch(authProvider);

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          16,
          16,
          16,
          16 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                AppIcons.build(AppIcons.swapUser, size: 22, color: tokens.accent),
                const SizedBox(width: 8),
                Text(
                  'تبديل الكاشير برمز PIN',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ],
            ),
            const SizedBox(height: 14),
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
                labelText: 'أدخل رمز PIN',
                counterText: '',
              ),
            ),
            if (auth.errorMessage != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(auth.errorMessage!, style: TextStyle(color: tokens.danger)),
            ],
            const SizedBox(height: 14),
            SizedBox(
              height: ms.primaryActionHeight,
              child: FilledButton(
                onPressed: auth.isBusy
                    ? null
                    : () async {
                        final bool ok = await ref
                            .read(authProvider.notifier)
                            .switchWithPin(_pinCtrl.text);
                        if (!context.mounted) return;
                        if (ok) {
                          ref.read(toastProvider.notifier).success('تم التبديل.');
                          Navigator.of(context).pop();
                        }
                      },
                child: const Text('تأكيد التبديل'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
