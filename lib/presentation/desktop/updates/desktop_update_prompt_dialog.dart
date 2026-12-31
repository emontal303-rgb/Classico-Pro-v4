import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/core/updates/update_controller.dart';
import 'package:classico_pro/core/updates/update_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Runs update installation safely on Desktop. When active sessions or open
/// lounge invoices exist, shows a confirmation dialog reassuring the user that
/// WAL flush + pre-update snapshot will preserve all live timers and orders.
Future<void> runDesktopInstallWithConfirm(
  BuildContext context,
  WidgetRef ref,
) async {
  final UpdateInstallOutcome outcome = await ref
      .read(updateProvider.notifier)
      .installNow(forceWhileActive: false);
  if (!context.mounted) return;
  if (outcome == UpdateInstallOutcome.failed) {
    ref.read(toastProvider.notifier).error(
      ref.read(updateProvider).errorMessage ?? 'تعذر تشغيل المثبّت.',
    );
    return;
  }
  if (outcome != UpdateInstallOutcome.deferredActiveSessions) return;

  final int count = ref.read(updateProvider).activeSessionsCount;
  final AppTokens t = AppTokens.of(context);
  final bool? confirmed = await showDialog<bool>(
    context: context,
    builder: (BuildContext ctx) => AlertDialog(
      backgroundColor: t.surfaceElevated,
      title: Row(
        children: <Widget>[
          AppIcons.build(AppIcons.shieldWarning, size: 22, color: t.warning),
          const SizedBox(width: 8),
          const Expanded(child: Text('حفظ المعاملات المفتوحة والتحديث؟')),
        ],
      ),
      content: Text(
        'يوجد حالياً $count جلسة/فاتورة مفتوحة.\n'
        'سيتم حفظ جميع البيانات وتفريغ سجل SQLite (WAL) وأخذ نسخة أمان تلقائية '
        'قبل التثبيت، وستستمر عدادات الأجهزة والفواتير المفتوحة من نفس اللحظة بعد إعادة الفتح.',
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('لاحقاً'),
        ),
        FilledButton.icon(
          onPressed: () => Navigator.of(ctx).pop(true),
          icon: AppIcons.build(AppIcons.check, size: 16, color: t.onAccent),
          label: const Text('حفظ وتثبيت الآن'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  final UpdateInstallOutcome forced = await ref
      .read(updateProvider.notifier)
      .installNow(forceWhileActive: true);
  if (!context.mounted) return;
  if (forced == UpdateInstallOutcome.failed) {
    ref.read(toastProvider.notifier).error(
      ref.read(updateProvider).errorMessage ?? 'تعذر تشغيل المثبّت.',
    );
  }
}

/// Desktop-only modal update prompt dialog showing version transition,
/// release notes, live download progress, active-session warning, and
/// `تنزيل وتحديث الآن` / `لاحقاً`.
class DesktopUpdatePromptDialog extends ConsumerWidget {
  const DesktopUpdatePromptDialog({super.key});

  static bool _isOpen = false;
  static String? lastPromptedVersion;

  static Future<void> show(BuildContext context, {bool force = false}) async {
    if (_isOpen) return;
    _isOpen = true;
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: !force,
        builder: (BuildContext _) => const DesktopUpdatePromptDialog(),
      );
    } finally {
      _isOpen = false;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens t = AppTokens.of(context);
    final UpdateState update = ref.watch(updateProvider);
    final UpdateManifest? m = update.manifest;
    final bool isForced = update.isForced;
    final Color accent = isForced
        ? t.danger
        : (t.isDark ? t.accent : t.accentStrong);
    final Color softBg = isForced ? t.dangerSoft : t.accentSoft;
    final bool downloading = update.phase == UpdatePhase.downloading;
    final bool ready = update.phase == UpdatePhase.readyToInstall;

    return PopScope(
      canPop: !isForced,
      child: Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Container(
            padding: const EdgeInsetsDirectional.all(24),
            decoration: BoxDecoration(
              color: t.surfaceElevated,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: accent.withValues(alpha: 0.45), width: 1.3),
              boxShadow: <BoxShadow>[
                BoxShadow(color: t.shadowSoft, blurRadius: 30, offset: const Offset(0, 12)),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: softBg,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Center(
                        child: AppIcons.build(AppIcons.cloudArrowDown, size: 28, color: accent),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            isForced ? 'تحديث أمني إلزامي متاح' : 'تحديث جديد متاح!',
                            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              'v${update.currentVersion}  →  v${m?.version ?? ''}',
                              style: AppTypography.tabular(
                                Theme.of(context).textTheme.labelLarge ?? const TextStyle(fontSize: 14),
                              ).copyWith(color: accent, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (m != null && m.releaseNotes.trim().isNotEmpty) ...<Widget>[
                  Text(
                    'ما الجديد في هذا الإصدار:',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: t.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    constraints: const BoxConstraints(maxHeight: 150),
                    padding: const EdgeInsetsDirectional.all(12),
                    decoration: BoxDecoration(
                      color: t.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: t.borderSubtle),
                    ),
                    child: SingleChildScrollView(
                      child: Text(m.releaseNotes.trim(), style: Theme.of(context).textTheme.bodyMedium),
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                if (update.activeSessionsCount > 0)
                  Container(
                    margin: const EdgeInsetsDirectional.only(bottom: 12),
                    padding: const EdgeInsetsDirectional.all(10),
                    decoration: BoxDecoration(
                      color: t.warningSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'يوجد ${update.activeSessionsCount} جلسة/فاتورة مفتوحة — سيتم حفظها تلقائياً ومتابعة العدادات بعد التحديث.',
                      style: TextStyle(color: t.warning, fontWeight: FontWeight.w700, fontSize: 12.5),
                    ),
                  ),
                if (downloading) ...<Widget>[
                  LinearProgressIndicator(
                    value: update.progress,
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    update.progress == null
                        ? 'جارٍ التنزيل...'
                        : 'جارٍ التنزيل... ${(update.progress! * 100).round()}%',
                    textAlign: TextAlign.center,
                    style: AppTypography.tabular(
                      TextStyle(fontSize: 12.5, color: t.textSecondary, fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (update.errorMessage != null) ...<Widget>[
                  Text(
                    update.errorMessage!,
                    style: TextStyle(color: t.danger, fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 10),
                ],
                Row(
                  children: <Widget>[
                    if (!isForced) ...<Widget>[
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                          onPressed: () {
                            ref.read(updateProvider.notifier).deferAfterShift();
                            Navigator.of(context).pop();
                          },
                          child: Text(downloading ? 'إخفاء' : 'لاحقاً'),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: accent,
                          foregroundColor: isForced ? Theme.of(context).colorScheme.onError : t.onAccent,
                          minimumSize: const Size.fromHeight(44),
                        ),
                        onPressed: downloading
                            ? null
                            : () async {
                                if (ready) {
                                  await runDesktopInstallWithConfirm(context, ref);
                                } else {
                                  await ref.read(updateProvider.notifier).downloadAvailable();
                                }
                              },
                        icon: AppIcons.build(
                          ready ? AppIcons.check : AppIcons.cloudArrowDown,
                          size: 18,
                          color: isForced ? Theme.of(context).colorScheme.onError : t.onAccent,
                        ),
                        label: Text(
                          ready
                              ? 'تثبيت التحديث الآن'
                              : (downloading ? 'جارٍ التنزيل...' : 'تنزيل وتحديث الآن'),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ).animate().fadeIn(duration: 200.ms).scale(begin: const Offset(0.95, 0.95), end: const Offset(1, 1)),
        ),
      ),
    );
  }
}
