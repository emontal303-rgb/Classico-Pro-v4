import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/desktop/theme/desktop_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Corner toast stack for Windows Desktop backed by UUID-keyed [toastProvider].
class DesktopToastHost extends ConsumerWidget {
  const DesktopToastHost({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<AppToast> toasts = ref.watch(toastProvider);
    if (toasts.isEmpty) {
      return const SizedBox.shrink();
    }

    final DesktopDesignSystem ds = DesktopDesignSystem.of(context);
    return PositionedDirectional(
      bottom: ds.statusBarHeight + 12,
      start: 16,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: toasts
              .map(
                (AppToast toast) => Padding(
                  key: ValueKey<String>(toast.id),
                  padding: const EdgeInsetsDirectional.only(top: 8),
                  child: _DesktopToastCard(
                    toast: toast,
                    onDismiss: () =>
                        ref.read(toastProvider.notifier).dismiss(toast.id),
                  ),
                ),
              )
              .toList(growable: false),
        ),
      ),
    );
  }
}

class _DesktopToastCard extends StatelessWidget {
  const _DesktopToastCard({required this.toast, required this.onDismiss});

  final AppToast toast;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final DesktopDesignSystem ds = DesktopDesignSystem.of(context);

    final (Color accent, IconData icon) = switch (toast.severity) {
      ToastSeverity.success => (tokens.success, AppIcons.success),
      ToastSeverity.warning => (tokens.warning, AppIcons.warning),
      ToastSeverity.error => (tokens.danger, AppIcons.warning),
      ToastSeverity.info => (tokens.info, AppIcons.info),
    };

    return Material(
      color: tokens.surfaceElevated,
      borderRadius: BorderRadius.circular(ds.controlRadius + 2),
      elevation: 0,
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 8, 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(ds.controlRadius + 2),
          border: Border.all(color: tokens.borderStrong),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: tokens.shadowSoft,
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 3,
              height: 28,
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 10),
            AppIcons.build(icon, size: 18, color: accent),
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (toast.title != null)
                    Text(
                      toast.title!,
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                  Text(
                    toast.message,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: tokens.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: onDismiss,
              visualDensity: VisualDensity.compact,
              tooltip: 'إغلاق الإشعار',
              icon: AppIcons.build(
                AppIcons.close,
                size: 14,
                color: tokens.textSecondary,
              ),
            ),
          ],
        ),
      ),
    )
        .animate()
        .fadeIn(duration: const Duration(milliseconds: 180))
        .slideY(begin: 0.15, end: 0, curve: Curves.easeOutCubic);
  }
}
