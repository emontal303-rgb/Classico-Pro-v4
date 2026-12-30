import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/mobile/theme/mobile_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Top floating toast stack for Android Mobile with `>= 48dp` dismiss target
/// and swipe-to-dismiss gesture.
class MobileToastHost extends ConsumerWidget {
  const MobileToastHost({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<AppToast> toasts = ref.watch(toastProvider);
    if (toasts.isEmpty) {
      return const SizedBox.shrink();
    }

    final MobileDesignSystem ms = MobileDesignSystem.of(context);
    final double topInset =
        MediaQuery.of(context).padding.top + ms.appBarHeight + 6;
    return PositionedDirectional(
      top: topInset,
      start: 12,
      end: 12,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: toasts
            .map(
              (AppToast toast) => Padding(
                key: ValueKey<String>(toast.id),
                padding: const EdgeInsetsDirectional.only(bottom: 8),
                child: Dismissible(
                  key: ValueKey<String>('dismiss_${toast.id}'),
                  onDismissed: (_) =>
                      ref.read(toastProvider.notifier).dismiss(toast.id),
                  child: _MobileToastCard(
                    toast: toast,
                    onDismiss: () =>
                        ref.read(toastProvider.notifier).dismiss(toast.id),
                  ),
                ),
              ),
            )
            .toList(growable: false),
      ),
    );
  }
}

class _MobileToastCard extends StatelessWidget {
  const _MobileToastCard({required this.toast, required this.onDismiss});

  final AppToast toast;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final MobileDesignSystem ms = MobileDesignSystem.of(context);

    final (Color accent, IconData icon) = switch (toast.severity) {
      ToastSeverity.success => (tokens.success, AppIcons.success),
      ToastSeverity.warning => (tokens.warning, AppIcons.warning),
      ToastSeverity.error => (tokens.danger, AppIcons.warning),
      ToastSeverity.info => (tokens.info, AppIcons.info),
    };

    return Material(
      color: tokens.surfaceElevated,
      borderRadius: BorderRadius.circular(ms.cardRadius - 2),
      child: Container(
        constraints: BoxConstraints(minHeight: ms.minTouchTarget),
        padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 4, 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(ms.cardRadius - 2),
          border: Border.all(color: accent, width: 1.1),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: tokens.shadowSoft,
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: <Widget>[
            AppIcons.build(icon, size: 20, color: accent),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                toast.title != null
                    ? '${toast.title!}: ${toast.message}'
                    : toast.message,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
            IconButton(
              onPressed: onDismiss,
              tooltip: 'إغلاق الإشعار',
              constraints: BoxConstraints(
                minWidth: ms.minTouchTarget,
                minHeight: ms.minTouchTarget,
              ),
              icon: AppIcons.build(
                AppIcons.close,
                size: 16,
                color: tokens.textSecondary,
              ),
            ),
          ],
        ),
      ),
    )
        .animate()
        .fadeIn(duration: const Duration(milliseconds: 180))
        .slideY(begin: -0.15, end: 0, curve: Curves.easeOutCubic);
  }
}
