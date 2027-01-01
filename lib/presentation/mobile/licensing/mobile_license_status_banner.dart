import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:flutter/material.dart';

/// Semantic styling resolved for a Mobile [LicenseState] across Dark & Light.
typedef MobileLicenseVisuals = ({
  Color accent,
  Color accentSoft,
  Color onAvatar,
  AppIcon icon,
  String subtitle,
});

MobileLicenseVisuals resolveMobileLicenseVisuals(
  BuildContext context,
  LicenseState license,
) {
  final AppTokens tokens = AppTokens.of(context);
  final ColorScheme cs = Theme.of(context).colorScheme;
  return switch (license.status) {
    LicenseStatus.licensedActive => (
      accent: tokens.success,
      accentSoft: tokens.successSoft,
      onAvatar: cs.onTertiary,
      icon: AppIcons.shield,
      subtitle: license.isLinkedSubordinate
          ? 'مرتبط باشتراك الجهاز الرئيسي'
          : 'اشتراك تجاري نشط ومفعّل',
    ),
    LicenseStatus.trialActive => (
      accent: tokens.info,
      accentSoft: tokens.infoSoft,
      onAvatar: tokens.onAccent,
      icon: AppIcons.clock,
      subtitle: 'فترة تجريبية مجانية نشطة',
    ),
    LicenseStatus.expired => (
      accent: tokens.warning,
      accentSoft: tokens.warningSoft,
      onAvatar: tokens.onAccent,
      icon: AppIcons.warning,
      subtitle: 'انتهت صلاحية الاشتراك',
    ),
    LicenseStatus.clockTampered => (
      accent: tokens.danger,
      accentSoft: tokens.dangerSoft,
      onAvatar: cs.onError,
      icon: AppIcons.shieldWarning,
      subtitle: 'تم اكتشاف تغيير في تاريخ الهاتف',
    ),
    LicenseStatus.invalid => (
      accent: tokens.danger,
      accentSoft: tokens.dangerSoft,
      onAvatar: cs.onError,
      icon: AppIcons.shieldWarning,
      subtitle: 'الترخيص غير مفعّل أو موقوف',
    ),
  };
}

String? formatMobileExpiryDate(LicenseState license) {
  final String? iso = license.expiresDateIso;
  if (iso == null || iso.length != 10) return null;
  final List<String> parts = iso.split('-');
  if (parts.length != 3) return iso;
  return '${parts[2]}-${parts[1]}-${parts[0]}';
}

String _daysUnitLabel(int days) {
  if (days >= 3650) return 'دائم';
  if (days <= 0) return 'منتهي';
  if (days == 1) return 'يوم متبقي';
  if (days >= 2 && days <= 10) return 'أيام متبقية';
  return 'يوماً متبقياً';
}

String _planLabel(String plan) {
  final String key = plan.trim().toLowerCase();
  return switch (key) {
    'trial' => 'تجريبية',
    'monthly' => 'شهري',
    'quarterly' => 'ربع سنوي',
    'yearly' || 'annual' => 'سنوي',
    'lifetime' || 'permanent' => 'مدى الحياة',
    _ => plan.trim().isEmpty ? 'قياسية' : plan.trim(),
  };
}

/// Mobile-only hero subscription banner inspired by Count Marble, tuned for
/// narrow 360dp viewports and up to 120% text scaling with zero overflow.
class MobileLicenseStatusBanner extends StatelessWidget {
  const MobileLicenseStatusBanner({
    super.key,
    required this.license,
    required this.visuals,
  });

  final LicenseState license;
  final MobileLicenseVisuals visuals;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final Color accent = visuals.accent;
    final int days = license.remainingDays;
    final bool isPermanent = days >= 3650;
    final String? expiryText = formatMobileExpiryDate(license);
    final Color avatarBottom =
        Color.lerp(accent, tokens.canvas, tokens.isDark ? 0.14 : 0.18) ??
        accent;

    return Container(
      padding: const EdgeInsetsDirectional.all(12),
      decoration: BoxDecoration(
        color: tokens.isDark
            ? accent.withValues(alpha: 0.08)
            : accent.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: accent.withValues(alpha: tokens.isDark ? 0.34 : 0.30),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    AppIcons.build(AppIcons.calendar, size: 15, color: accent),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'الرصيد المتبقي',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: tokens.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (expiryText != null)
                  Container(
                    padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: accent.withValues(
                          alpha: tokens.isDark ? 0.55 : 0.45,
                        ),
                        width: 1.2,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          isPermanent ? 'الصلاحية' : 'صالح حتى',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: tokens.textSecondary,
                          ),
                        ),
                        if (isPermanent)
                          Text(
                            'غير محدود',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: accent,
                            ),
                          )
                        else
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(
                                expiryText,
                                style: AppTypography.tabular(
                                  const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 0.4,
                                  ),
                                ).copyWith(color: accent),
                              ),
                            ),
                          ),
                      ],
                    ),
                  )
                else
                  Text(
                    license.isAllowed
                        ? 'محدّث سحابياً'
                        : 'فعّل مفتاحاً للمتابعة',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: tokens.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: <Widget>[
                    Text(
                      '${_planLabel(license.plan)} • ${license.maxDevices} أجهزة',
                      style: AppTypography.tabular(
                        TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: tokens.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          // Prominent Touch-Scale Remaining Days Avatar
          Container(
            constraints: const BoxConstraints(minWidth: 88, minHeight: 82),
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: AlignmentDirectional.topStart,
                end: AlignmentDirectional.bottomEnd,
                colors: <Color>[accent, avatarBottom],
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: visuals.onAvatar.withValues(alpha: 0.16),
              ),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: accent.withValues(alpha: tokens.isDark ? 0.30 : 0.28),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Text(
                  isPermanent ? '∞' : '$days',
                  style: AppTypography.tabular(
                    TextStyle(
                      fontSize: isPermanent ? 32 : (days >= 1000 ? 22 : 28),
                      fontWeight: FontWeight.w900,
                      height: 1.0,
                      color: visuals.onAvatar,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _daysUnitLabel(days),
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: visuals.onAvatar.withValues(alpha: 0.92),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
