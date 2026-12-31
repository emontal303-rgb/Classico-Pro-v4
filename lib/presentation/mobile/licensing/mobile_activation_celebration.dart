import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

/// Native Android celebration bottom sheet displayed when a `CP1` license is
/// activated or renewed on mobile.
class MobileActivationCelebration extends StatelessWidget {
  const MobileActivationCelebration({
    super.key,
    required this.planLabel,
    required this.businessName,
    this.expiresLabel,
    this.maxDevices,
  });

  final String planLabel;
  final String businessName;
  final String? expiresLabel;
  final int? maxDevices;

  static Future<void> show(
    BuildContext context, {
    required String planLabel,
    required String businessName,
    String? expiresLabel,
    int? maxDevices,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext _) => MobileActivationCelebration(
        planLabel: planLabel,
        businessName: businessName,
        expiresLabel: expiresLabel,
        maxDevices: maxDevices,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(20, 14, 20, 22),
        decoration: BoxDecoration(
          color: tokens.surfaceElevated,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(color: tokens.success.withValues(alpha: 0.4)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const SizedBox(height: 6),
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: tokens.successSoft,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: AppIcons.build(
                  AppIcons.success,
                  size: 36,
                  color: tokens.success,
                ),
              ),
            ).animate().scale(
              begin: const Offset(0.5, 0.5),
              end: const Offset(1, 1),
              duration: const Duration(milliseconds: 380),
              curve: Curves.elasticOut,
            ),
            const SizedBox(height: 14),
            Semantics(
              header: true,
              liveRegion: true,
              child: Text(
                'تم تفعيل اشتراكك بنجاح!',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'حساب «$businessName» فعّال وجاهز للاستخدام الفوري.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: tokens.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            _InfoRow(
              icon: AppIcons.trophy,
              label: 'الباقة',
              value: planLabel,
              color: tokens.success,
            ),
            if (expiresLabel != null && expiresLabel!.isNotEmpty)
              _InfoRow(
                icon: AppIcons.calendar,
                label: 'صالح حتى',
                value: expiresLabel!,
                color: tokens.isDark ? tokens.accent : tokens.accentStrong,
              ),
            if (maxDevices != null && maxDevices! > 0)
              _InfoRow(
                icon: AppIcons.devices,
                label: 'الحد الأقصى للأجهزة',
                value: '$maxDevices',
                color: tokens.purple,
              ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: tokens.success,
                  foregroundColor: tokens.canvas,
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('متابعة'),
              ),
            ),
          ],
        ),
      ).animate().fadeIn(duration: const Duration(milliseconds: 200)),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final AppIcon icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    return Container(
      margin: const EdgeInsetsDirectional.only(bottom: 8),
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Row(
        children: <Widget>[
          AppIcons.build(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: tokens.textSecondary,
            ),
          ),
          const Spacer(),
          Text(
            value,
            style: AppTypography.tabular(
              Theme.of(context).textTheme.labelLarge ?? const TextStyle(fontSize: 14),
            ).copyWith(color: tokens.textPrimary, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}
