import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/presentation/desktop/licensing/desktop_license_activation_card.dart';
import 'package:classico_pro/presentation/desktop/theme/desktop_tokens.dart';
import 'package:flutter/material.dart';

/// Full-window Desktop lock screen displayed only when the license expires,
/// is suspended/revoked, or clock tampering is detected.
class DesktopLicenseLockScreen extends StatelessWidget {
  const DesktopLicenseLockScreen({super.key, required this.license});

  final LicenseState license;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final DesktopDesignSystem ds = DesktopDesignSystem.of(context);

    return Material(
      color: tokens.canvas,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: SingleChildScrollView(
            padding: EdgeInsetsDirectional.all(ds.panelPadding * 1.5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: tokens.dangerSoft,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  alignment: Alignment.center,
                  child: AppIcons.build(
                    AppIcons.lock,
                    size: 34,
                    color: tokens.danger,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  license.status == LicenseStatus.clockTampered
                      ? 'تم اكتشاف تغيير في تاريخ الجهاز'
                      : 'التطبيق مقفول — يلزم تفعيل الاشتراك',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 6),
                Text(
                  license.message,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: tokens.textSecondary,
                  ),
                ),
                const SizedBox(height: 18),
                const DesktopLicenseActivationCard(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
