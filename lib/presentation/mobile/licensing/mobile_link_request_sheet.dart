import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/presentation/mobile/theme/mobile_tokens.dart';
import 'package:flutter/material.dart';

/// Touch-first Android consent bottom sheet for incoming Master link requests.
class MobileLinkRequestSheet extends StatelessWidget {
  const MobileLinkRequestSheet({
    super.key,
    required this.request,
    required this.onApprove,
    required this.onReject,
  });

  final IncomingLinkRequest request;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final MobileDesignSystem ms = MobileDesignSystem.of(context);

    return SizedBox.expand(
      child: Material(
        color: tokens.scrim,
        child: Align(
          alignment: AlignmentDirectional.bottomCenter,
          child: SafeArea(
            child: Container(
              width: double.infinity,
              padding: EdgeInsetsDirectional.all(ms.cardPadding),
              decoration: BoxDecoration(
                color: tokens.surface,
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(ms.cardRadius + 4),
                ),
                border: Border.all(color: tokens.borderSubtle),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      AppIcons.build(
                        AppIcons.shield,
                        size: 24,
                        color: tokens.accent,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'طلب ربط من جهاز رئيسي',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'يطلب «${request.businessName}» ربط هذا الهاتف باسم '
                    '«${request.employeeName}» بدور (\u2066${request.role}\u2069).',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsetsDirectional.all(10),
                    decoration: BoxDecoration(
                      color: tokens.warningSoft,
                      borderRadius: BorderRadius.circular(ms.controlRadius),
                    ),
                    child: Text(
                      'الموافقة تستبدل أي بيانات محلية مؤقتة وتنقل الهاتف لشجرة النشاط الرئيسي.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: tokens.warning,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    height: ms.primaryActionHeight,
                    child: FilledButton(
                      onPressed: onApprove,
                      child: const Text('موافقة وربط الهاتف'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: ms.minTouchTarget,
                    child: OutlinedButton(
                      onPressed: onReject,
                      child: const Text('رفض الطلب'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
