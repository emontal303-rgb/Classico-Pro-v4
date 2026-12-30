import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/presentation/desktop/theme/desktop_tokens.dart';
import 'package:flutter/material.dart';

/// Explicit consent dialog for accepting/rejecting a Master link request.
class DesktopLinkRequestDialog extends StatelessWidget {
  const DesktopLinkRequestDialog({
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
    final DesktopDesignSystem ds = DesktopDesignSystem.of(context);

    return SizedBox.expand(
      child: Material(
        color: tokens.scrim,
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: ds.dialogMaxWidth),
            child: Container(
              padding: EdgeInsetsDirectional.all(ds.panelPadding * 1.25),
              decoration: BoxDecoration(
                color: tokens.surface,
                borderRadius: BorderRadius.circular(ds.cardRadius + 2),
                border: Border.all(color: tokens.borderSubtle),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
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
                          'طلب ربط جهاز جديد',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'يطلب النشاط «${request.businessName}» ربط هذا الجهاز باسم '
                    '«${request.employeeName}» بصلاحية (\u2066${request.role}\u2069).',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsetsDirectional.all(10),
                    decoration: BoxDecoration(
                      color: tokens.warningSoft,
                      borderRadius: BorderRadius.circular(ds.controlRadius),
                    ),
                    child: Text(
                      'تنبيه: عند الموافقة سيتم استبدال أي بيانات محلية مؤقتة والانضمام لشجرة النشاط الرئيسي.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: tokens.warning,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: <Widget>[
                      OutlinedButton(
                        onPressed: onReject,
                        child: const Text('رفض'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: onApprove,
                        child: const Text('موافقة وربط'),
                      ),
                    ],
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
