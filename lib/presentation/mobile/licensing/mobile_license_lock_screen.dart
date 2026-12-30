import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/presentation/mobile/licensing/mobile_license_activation_card.dart';
import 'package:classico_pro/presentation/mobile/theme/mobile_tokens.dart';
import 'package:flutter/material.dart';

/// Full-screen Android lock screen respecting `SafeArea` and keyboard insets.
class MobileLicenseLockScreen extends StatelessWidget {
  const MobileLicenseLockScreen({super.key, required this.license});

  final LicenseState license;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final MobileDesignSystem ms = MobileDesignSystem.of(context);

    return Material(
      color: tokens.canvas,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsetsDirectional.fromSTEB(
            ms.screenPadding,
            ms.cardPadding,
            ms.screenPadding,
            ms.cardPadding + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Center(
                child: Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: tokens.dangerSoft,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  alignment: Alignment.center,
                  child: AppIcons.build(
                    AppIcons.lock,
                    size: 30,
                    color: tokens.danger,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                license.status == LicenseStatus.clockTampered
                    ? 'تم اكتشاف تغيير في تاريخ الهاتف'
                    : 'يلزم تفعيل الاشتراك للمتابعة',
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
              const SizedBox(height: 16),
              const MobileLicenseActivationCard(),
            ],
          ),
        ),
      ),
    );
  }
}
