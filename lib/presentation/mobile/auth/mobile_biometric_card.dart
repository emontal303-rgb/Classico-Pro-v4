import 'dart:async';

import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

/// Luxurious, high-trust Android Fingerprint login panel with concentric
/// pulsing glow rings, haptic feedback, and crisp Dark/Light contrast.
class MobileBiometricCard extends StatelessWidget {
  const MobileBiometricCard({
    super.key,
    required this.userName,
    required this.isBusy,
    required this.onPressed,
    this.errorMessage,
  });

  final String userName;
  final bool isBusy;
  final VoidCallback onPressed;
  final String? errorMessage;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final Color accent = tokens.isDark ? tokens.accent : tokens.accentStrong;

    return Container(
      margin: const EdgeInsetsDirectional.only(bottom: 18),
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 18, vertical: 20),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: accent.withValues(alpha: 0.35),
          width: 1.2,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: accent.withValues(alpha: tokens.isDark ? 0.14 : 0.08),
            blurRadius: 28,
            spreadRadius: 1,
          ),
          BoxShadow(
            color: tokens.shadowSoft,
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: <Widget>[
          Text(
            'الدخول السريع بالبصمة',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            userName.isNotEmpty ? 'مرحباً بعودتك، $userName' : 'اضغط للمسح والتحقق الفوري',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: tokens.textSecondary,
            ),
          ),
          const SizedBox(height: 18),
          Semantics(
            button: true,
            label: 'تسجيل الدخول بالبصمة',
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: isBusy
                  ? null
                  : () {
                      unawaited(HapticFeedback.mediumImpact());
                      onPressed();
                    },
              child: SizedBox(
                width: 112,
                height: 112,
                child: Stack(
                  alignment: Alignment.center,
                  children: <Widget>[
                    // Outer pulsing halo ring
                    Container(
                      width: 108,
                      height: 108,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: accent.withValues(alpha: 0.25),
                          width: 2,
                        ),
                      ),
                    )
                        .animate(onPlay: (c) => c.repeat(reverse: true))
                        .scale(
                          begin: const Offset(0.92, 0.92),
                          end: const Offset(1.04, 1.04),
                          duration: 1400.ms,
                          curve: Curves.easeInOut,
                        )
                        .fade(begin: 0.45, end: 1.0, duration: 1400.ms),
                    // Middle glow disc
                    Container(
                      width: 86,
                      height: 86,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: <Color>[
                            accent.withValues(alpha: tokens.isDark ? 0.30 : 0.20),
                            accent.withValues(alpha: 0.05),
                          ],
                        ),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.6),
                          width: 1.6,
                        ),
                      ),
                    ),
                    // Core fingerprint sensor button
                    Container(
                      width: 66,
                      height: 66,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: tokens.surfaceElevated,
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: accent.withValues(alpha: 0.28),
                            blurRadius: 16,
                          ),
                        ],
                      ),
                      child: Center(
                        child: isBusy
                            ? SizedBox(
                                width: 28,
                                height: 28,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.6,
                                  color: accent,
                                ),
                              )
                            : Icon(
                                Icons.fingerprint_rounded,
                                size: 38,
                                color: accent,
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          if (errorMessage != null && errorMessage!.isNotEmpty)
            Container(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: 12,
                vertical: 6,
              ),
              decoration: BoxDecoration(
                color: tokens.dangerSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                errorMessage!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: tokens.danger,
                ),
              ),
            )
          else
            Text(
              'المس المستشعر للتحقق الآمن ببصمة الهاتف',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: accent,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    ).animate().fadeIn(duration: 280.ms).slideY(begin: 0.06, end: 0);
  }
}
