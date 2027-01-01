import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/mobile/theme/mobile_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Single minimal luxury toast with shimmer flash & swipe-to-dismiss
/// for Android Mobile (never stacks multiple toasts!).
class MobileToastHost extends ConsumerWidget {
  const MobileToastHost({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<AppToast> toasts = ref.watch(toastProvider);
    if (toasts.isEmpty) return const SizedBox.shrink();

    final AppToast latest = toasts.last;
    final double bottomInset = MediaQuery.of(context).padding.bottom + 84;
    return PositionedDirectional(
      bottom: bottomInset,
      start: 16,
      end: 16,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Dismissible(
            key: ValueKey<String>('dismiss_${latest.id}'),
            onDismissed: (_) =>
                ref.read(toastProvider.notifier).dismiss(latest.id),
            child: _MobileToastCard(
              key: ValueKey<String>(latest.id),
              toast: latest,
              onDismiss: () =>
                  ref.read(toastProvider.notifier).dismiss(latest.id),
            ),
          ),
        ),
      ),
    );
  }
}

class _MobileToastCard extends StatelessWidget {
  const _MobileToastCard({
    super.key,
    required this.toast,
    required this.onDismiss,
  });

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
        borderRadius: BorderRadius.circular(99),
        child: Container(
          constraints: BoxConstraints(minHeight: ms.minTouchTarget),
          padding: const EdgeInsetsDirectional.fromSTEB(10, 6, 4, 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(99),
            border: Border.all(
              color: accent.withValues(alpha: 0.65),
              width: 1.2,
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: accent.withValues(alpha: 0.24),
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
              IconButton(
                onPressed: onDismiss,
                tooltip: 'إغلاق الإشعار',
                constraints: BoxConstraints(
                  minWidth: ms.minTouchTarget - 8,
                  minHeight: ms.minTouchTarget - 8,
                ),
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
          color: accent.withValues(alpha: 0.34),
        );
  }
}