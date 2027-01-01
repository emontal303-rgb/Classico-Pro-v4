import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:flutter/material.dart';

/// Semantic styling resolved for a [LicenseState] across Dark & Light themes.
typedef DesktopLicenseVisuals = ({
  Color accent,
  Color accentSoft,
  Color onAvatar,
  AppIcon icon,
  String subtitle,
});

/// Resolves high-contrast semantic colors, icon, and status subtitle.
DesktopLicenseVisuals resolveDesktopLicenseVisuals(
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
      subtitle: 'تم اكتشاف تغيير في تاريخ الجهاز',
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

/// Formats canonical `YYYY-MM-DD` UTC expiry date as `DD-MM-YYYY` without
/// shifting across local timezone offsets (e.g. `23:59:59Z` in Cairo).
String? formatExpiryDisplayDate(LicenseState license) {
  final String? iso = license.expiresDateIso;
  if (iso == null || iso.length != 10) return null;
  final List<String> parts = iso.split('-');
  if (parts.length != 3) return iso;
  return '${parts[2]}-${parts[1]}-${parts[0]}';
}

String _daysUnitLabel(int days) {
  if (days >= 3650) return 'ترخيص دائم';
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

/// Prominent Desktop subscription summary banner inspired by Count Marble:
/// large bold remaining-days avatar on the end side paired with a high-contrast
/// highlighted expiry-date pill and plan metadata.
class DesktopLicenseStatusBanner extends StatelessWidget {
  const DesktopLicenseStatusBanner({
    super.key,
    required this.license,
    required this.visuals,
  });

  final LicenseState license;
  final DesktopLicenseVisuals visuals;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final Color accent = visuals.accent;
    final int days = license.remainingDays;
    final bool isPermanent = days >= 3650;
    final String? expiryText = formatExpiryDisplayDate(license);
    final Color avatarBottom =
        Color.lerp(accent, tokens.canvas, tokens.isDark ? 0.14 : 0.18) ??
        accent;

    return Container(
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 14, vertical: 13),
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
                        'الرصيد المتبقي بالاشتراك',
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
                      horizontal: 10,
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
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      runSpacing: 2,
                      children: <Widget>[
                        Text(
                          isPermanent ? 'الصلاحية:' : 'صالح حتى:',
                          style: TextStyle(
                            fontSize: 11.5,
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
                          Directionality(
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
                      ],
                    ),
                  )
                else
                  Text(
                    license.isAllowed
                        ? 'حالة الاشتراك محدّثة سحابياً'
                        : 'يرجى تفعيل مفتاح صالح للمتابعة',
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
                    _MetaChip(
                      icon: AppIcons.tag,
                      label: 'الخطة: ${_planLabel(license.plan)}',
                      tokens: tokens,
                    ),
                    _MetaChip(
                      icon: AppIcons.devices,
                      label: 'حتى ${license.maxDevices} أجهزة',
                      tokens: tokens,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          // Prominent Remaining Days Avatar Badge
          Container(
            constraints: const BoxConstraints(minWidth: 96, minHeight: 84),
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 14,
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
                  blurRadius: 12,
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
                      fontSize: isPermanent ? 34 : (days >= 1000 ? 24 : 30),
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
                    fontSize: 11,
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

class _MetaChip extends StatelessWidget {
  const _MetaChip({
    required this.icon,
    required this.label,
    required this.tokens,
  });

  final AppIcon icon;
  final String label;
  final AppTokens tokens;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: tokens.surfaceElevated,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          AppIcons.build(icon, size: 12, color: tokens.textSecondary),
          const SizedBox(width: 4),
          Text(
            label,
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
    );
  }
}
