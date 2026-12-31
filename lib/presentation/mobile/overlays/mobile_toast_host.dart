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

    final double bottomInset = MediaQuery.of(context).padding.bottom + 84;
    return PositionedDirectional(
      bottom: bottomInset,
      start: 16,
      end: 16,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: toasts
                .map(
                  (AppToast toast) => Padding(
                    key: ValueKey<String>(toast.id),
                    padding: const EdgeInsetsDirectional.only(top: 8),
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
        ),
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

    final (Color accent, Color softBg, IconData icon) = switch (toast.severity) {
      ToastSeverity.success => (tokens.success, tokens.successSoft, AppIcons.success),
      ToastSeverity.warning => (tokens.warning, tokens.warningSoft, AppIcons.warning),
      ToastSeverity.error => (tokens.danger, tokens.dangerSoft, AppIcons.warning),
      ToastSeverity.info => (tokens.info, tokens.infoSoft, AppIcons.info),
    };

    return Semantics(
      container: true,
      liveRegion: true,
      label: toast.title != null
          ? '${toast.title}: ${toast.message}'
          : toast.message,
      child: Material(
        color: tokens.surfaceElevated,
        borderRadius: BorderRadius.circular(20),
        child: Container(
        constraints: BoxConstraints(minHeight: ms.minTouchTarget + 4),
        padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 6, 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: accent.withValues(alpha: 0.55), width: 1.2),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: tokens.shadowSoft,
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: softBg,
                shape: BoxShape.circle,
              ),
              child: Center(child: AppIcons.build(icon, size: 20, color: accent)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (toast.title != null)
                    Text(
                      toast.title!,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: tokens.textPrimary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  Text(
                    toast.message,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: tokens.textPrimary,
                    ),
                  ),
                ],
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
    ),
    )
        .animate()
        .fadeIn(duration: const Duration(milliseconds: 220))
        .slideY(begin: -0.2, end: 0, curve: Curves.easeOutBack);
  }
}
