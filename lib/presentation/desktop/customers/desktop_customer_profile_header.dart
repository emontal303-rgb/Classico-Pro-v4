import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:flutter/material.dart';

/// Polished header strip for `DesktopCustomerProfileDialog` featuring avatar
/// badge, color-coded balance pill, WhatsApp copy, PDF print, and close actions.
class DesktopCustomerProfileHeader extends StatelessWidget {
  const DesktopCustomerProfileHeader({
    super.key,
    required this.customer,
    required this.onCopyWhatsApp,
    required this.onPrintPdf,
    required this.onClose,
  });

  final CustomerRow customer;
  final VoidCallback onCopyWhatsApp;
  final VoidCallback onPrintPdf;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final Color balanceTone =
        customer.balancePiasters > 0 ? tokens.danger : tokens.success;
    final Color balanceBg =
        customer.balancePiasters > 0 ? tokens.dangerSoft : tokens.successSoft;
    final Color accentFg = tokens.isDark ? tokens.accent : tokens.accentStrong;

    return Row(
      children: <Widget>[
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: tokens.accentSoft,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Center(
            child: AppIcons.build(AppIcons.users, size: 23, color: accentFg),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                customer.name,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (customer.phone != null && customer.phone!.isNotEmpty)
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    customer.phone!,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: 14,
            vertical: 8,
          ),
          decoration: BoxDecoration(
            color: balanceBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: balanceTone.withValues(alpha: 0.4)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Text(
                customer.balancePiasters > 0 ? 'رصيد مدين' : 'الحساب خالص',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: balanceTone,
                ),
              ),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  Money.fromPiasters(customer.balancePiasters).formatEgp(),
                  style: AppTypography.tabular(
                    TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: balanceTone,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        IconButton.filledTonal(
          tooltip: 'نسخ تذكير واتساب',
          style: IconButton.styleFrom(backgroundColor: tokens.successSoft),
          onPressed: onCopyWhatsApp,
          icon: AppIcons.build(AppIcons.whatsapp, size: 19, color: tokens.success),
        ),
        const SizedBox(width: 4),
        IconButton.filledTonal(
          tooltip: 'طباعة كشف الحساب PDF',
          style: IconButton.styleFrom(backgroundColor: tokens.accentSoft),
          onPressed: onPrintPdf,
          icon: AppIcons.build(AppIcons.print, size: 19, color: accentFg),
        ),
        const SizedBox(width: 4),
        IconButton(
          tooltip: 'إغلاق',
          onPressed: onClose,
          icon: AppIcons.build(AppIcons.close, size: 18),
        ),
      ],
    );
  }
}
