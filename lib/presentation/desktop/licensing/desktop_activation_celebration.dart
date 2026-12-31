import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/presentation/desktop/theme/desktop_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

/// Joyful, calm fintech celebration dialog displayed on Windows Desktop when
/// a `CP1` subscription license is activated or renewed successfully.
class DesktopActivationCelebration extends StatelessWidget {
  const DesktopActivationCelebration({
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
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext _) => DesktopActivationCelebration(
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
    final DesktopDesignSystem ds = DesktopDesignSystem.of(context);
    final Color accentFg = tokens.isDark ? tokens.success : tokens.accentStrong;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Container(
          padding: EdgeInsetsDirectional.all(ds.panelPadding + 6),
          decoration: BoxDecoration(
            color: tokens.surfaceElevated,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: tokens.success.withValues(alpha: 0.45),
              width: 1.3,
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: tokens.success.withValues(alpha: 0.14),
                blurRadius: 36,
                spreadRadius: 2,
              ),
              BoxShadow(
                color: tokens.shadowSoft,
                blurRadius: 28,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: tokens.successSoft,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: tokens.success.withValues(alpha: 0.5),
                    width: 2,
                  ),
                ),
                child: Center(
                  child: AppIcons.build(
                    AppIcons.success,
                    size: 38,
                    color: tokens.success,
                  ),
                ),
              )
                  .animate()
                  .scale(
                    begin: const Offset(0.4, 0.4),
                    end: const Offset(1, 1),
                    duration: const Duration(milliseconds: 420),
                    curve: Curves.elasticOut,
                  ),
              const SizedBox(height: 16),
              Text(
                'مبروك! تم تفعيل اشتراكك بنجاح',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'أهلاً بك في Classico Pro — حساب «$businessName» جاهز الآن بكامل المزايا.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: tokens.textSecondary,
                ),
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: <Widget>[
                  _SummaryChip(
                    icon: AppIcons.trophy,
                    label: 'الباقة: $planLabel',
                    color: accentFg,
                    bg: tokens.successSoft,
                  ),
                  if (expiresLabel != null && expiresLabel!.isNotEmpty)
                    _SummaryChip(
                      icon: AppIcons.calendar,
                      label: 'حتى: $expiresLabel',
                      color: tokens.isDark ? tokens.accent : tokens.accentStrong,
                      bg: tokens.accentSoft,
                    ),
                  if (maxDevices != null && maxDevices! > 0)
                    _SummaryChip(
                      icon: AppIcons.devices,
                      label: 'الأجهزة: $maxDevices',
                      color: tokens.purple,
                      bg: tokens.purpleSoft,
                    ),
                ],
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: tokens.success,
                    foregroundColor: tokens.canvas,
                    minimumSize: const Size.fromHeight(44),
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  icon: AppIcons.build(
                    AppIcons.check,
                    size: 18,
                    color: tokens.canvas,
                  ),
                  label: const Text('ابدأ العمل الآن'),
                ),
              ),
            ],
          ),
        )
            .animate()
            .fadeIn(duration: const Duration(milliseconds: 220))
            .slideY(begin: 0.08, end: 0, curve: Curves.easeOutCubic),
      ),
    );
  }
}

class _SummaryChip extends StatelessWidget {
  const _SummaryChip({
    required this.icon,
    required this.label,
    required this.color,
    required this.bg,
  });

  final AppIcon icon;
  final String label;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          AppIcons.build(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: AppTypography.tabular(
              Theme.of(context).textTheme.labelMedium ?? const TextStyle(fontSize: 12),
            ).copyWith(color: color, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
