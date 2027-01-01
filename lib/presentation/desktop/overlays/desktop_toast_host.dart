import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/desktop/theme/desktop_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Single minimal luxury toast with shimmer flash for Windows Desktop.
class DesktopToastHost extends ConsumerWidget {
  const DesktopToastHost({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<AppToast> toasts = ref.watch(toastProvider);
    if (toasts.isEmpty) return const SizedBox.shrink();

    final AppToast latest = toasts.last;
    final DesktopDesignSystem ds = DesktopDesignSystem.of(context);
    return PositionedDirectional(
      bottom: ds.statusBarHeight + 18,
      start: 20,
      end: 20,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: _DesktopToastCard(
            key: ValueKey<String>(latest.id),
            toast: latest,
            onDismiss: () =>
                ref.read(toastProvider.notifier).dismiss(latest.id),
          ),
        ),
      ),
    );
  }
}

class _DesktopToastCard extends StatelessWidget {
  const _DesktopToastCard({
    super.key,
    required this.toast,
    required this.onDismiss,
  });

  final AppToast toast;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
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
        borderRadius: BorderRadius.circular(99),
        child: Container(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 6, 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(99),
            border: Border.all(
              color: accent.withValues(alpha: 0.65),
              width: 1.2,
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: accent.withValues(alpha: 0.22),
                blurRadius: 18,
                spreadRadius: 0,
              ),
              BoxShadow(
                color: tokens.shadowSoft,
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(color: softBg, shape: BoxShape.circle),
                child: Center(
                  child: AppIcons.build(icon, size: 17, color: accent),
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  toast.message,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: tokens.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                onPressed: onDismiss,
                tooltip: 'إغلاق الإشعار',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                padding: EdgeInsets.zero,
                icon: AppIcons.build(
                  AppIcons.close,
                  size: 14,
                  color: tokens.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    )
        .animate()
        .fadeIn(duration: const Duration(milliseconds: 180))
        .slideY(begin: 0.25, end: 0, curve: Curves.easeOutCubic)
        .scale(
          begin: const Offset(0.94, 0.94),
          end: const Offset(1, 1),
          curve: Curves.easeOutBack,
        )
        .shimmer(
          delay: const Duration(milliseconds: 120),
          duration: const Duration(milliseconds: 620),
          color: accent.withValues(alpha: 0.32),
        );
  }
}