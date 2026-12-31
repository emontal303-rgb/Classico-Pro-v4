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
      bottom: ds.statusBarHeight + 18,
      start: 20,
      end: 20,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: toasts
                .map(
                  (AppToast toast) => Padding(
                    key: ValueKey<String>(toast.id),
                    padding: const EdgeInsetsDirectional.only(top: 10),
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
        borderRadius: BorderRadius.circular(ds.cardRadius),
        elevation: 0,
        child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 8, 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(ds.cardRadius),
          border: Border.all(color: accent.withValues(alpha: 0.45)),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: tokens.shadowSoft,
              blurRadius: 22,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: softBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Center(child: AppIcons.build(icon, size: 20, color: accent)),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (toast.title != null)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(bottom: 2),
                      child: Text(
                        toast.title!,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: tokens.textPrimary,
                          fontWeight: FontWeight.w800,
                        ),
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
            const SizedBox(width: 4),
            IconButton(
              onPressed: onDismiss,
              tooltip: 'إغلاق الإشعار',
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
        .slideY(begin: 0.2, end: 0, curve: Curves.easeOutCubic)
        .scale(begin: const Offset(0.96, 0.96), end: const Offset(1, 1));
  }
}
