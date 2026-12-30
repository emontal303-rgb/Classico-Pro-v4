import 'dart:async';

import 'package:classico_pro/core/diagnostics/rotating_logger.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Global crash & rendering boundary wired before `runApp`.
///
/// Logs uncaught Flutter and platform errors to [RotatingLogger] with secret
/// redaction and renders a contrast-safe Arabic fallback instead of Flutter's
/// raw red screen in production builds.
abstract final class GlobalErrorBoundary {
  static void install(RotatingLogger logger) {
    FlutterError.onError = (FlutterErrorDetails details) {
      unawaited(
        logger.error(
          'FlutterError',
          details.exceptionAsString(),
          stackTrace: details.stack,
        ),
      );
      if (kDebugMode) {
        FlutterError.presentError(details);
      }
    };

    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      unawaited(
        logger.error(
          'PlatformDispatcher',
          'Unhandled asynchronous error',
          error: error,
          stackTrace: stack,
        ),
      );
      return true;
    };

    ErrorWidget.builder = (FlutterErrorDetails details) {
      return _SafeErrorFallback(details: details);
    };
  }
}

class _SafeErrorFallback extends StatelessWidget {
  const _SafeErrorFallback({required this.details});

  final FlutterErrorDetails details;

  @override
  Widget build(BuildContext context) {
    final ThemeData? maybeTheme =
        context.findAncestorWidgetOfExactType<Theme>()?.data;
    final bool isDark = maybeTheme != null
        ? maybeTheme.brightness == Brightness.dark
        : MediaQuery.maybePlatformBrightnessOf(context) != Brightness.light;
    final AppTokens tokens = isDark ? AppTokens.dark : AppTokens.light;
    final String summary = kDebugMode
        ? RotatingLogger.redact(details.exceptionAsString())
        : 'تم تسجيل الخطأ تلقائياً في السجل المحلي دون المساس بالبيانات.';

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Material(
        color: tokens.canvas,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Container(
              margin: const EdgeInsetsDirectional.all(16),
              padding: const EdgeInsetsDirectional.all(20),
              decoration: BoxDecoration(
                color: tokens.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: tokens.danger),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  AppIcons.build(
                    AppIcons.warning,
                    size: 36,
                    color: tokens.danger,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'حدث خطأ غير متوقع في عرض هذا الجزء',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: tokens.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    summary,
                    textAlign: TextAlign.center,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: 13,
                      color: tokens.textSecondary,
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
