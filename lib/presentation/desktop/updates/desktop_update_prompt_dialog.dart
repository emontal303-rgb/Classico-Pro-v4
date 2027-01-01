import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/core/updates/update_controller.dart';
import 'package:classico_pro/core/updates/update_models.dart';
import 'package:classico_pro/presentation/desktop/updates/desktop_update_dialog_sections.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Runs update installation safely on Desktop. When active sessions or open
/// lounge invoices exist, confirms that WAL flush + pre-update snapshot will
/// preserve all live timers and orders across restart.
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

/// Centered Desktop update modal matching CountMarble's exact clean design.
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

  Future<void> _downloadAndInstall(BuildContext context, WidgetRef ref) async {
    final UpdateState current = ref.read(updateProvider);
    if (current.phase == UpdatePhase.readyToInstall) {
      await runDesktopInstallWithConfirm(context, ref);
      return;
    }
    await ref.read(updateProvider.notifier).downloadAvailable();
    if (!context.mounted) return;
    if (ref.read(updateProvider).phase == UpdatePhase.readyToInstall) {
      await runDesktopInstallWithConfirm(context, ref);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens t = AppTokens.of(context);
    final ColorScheme cs = Theme.of(context).colorScheme;
    final UpdateState update = ref.watch(updateProvider);
    final bool isForced = update.isForced;
    final bool downloading = update.phase == UpdatePhase.downloading;
    final bool ready = update.phase == UpdatePhase.readyToInstall;
    final int sizeBytes = update.targetAsset?.sizeBytes ?? 0;
    final String sizeText =
        sizeBytes > 0 ? ' (${formatDesktopUpdateMb(sizeBytes)} MB)' : '';

    return PopScope(
      canPop: !isForced && !downloading,
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        backgroundColor: t.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: t.borderStrong, width: 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              DesktopUpdateDialogHeader(isForced: isForced),
              Padding(
                padding: const EdgeInsetsDirectional.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    DesktopUpdateVersionCompareRow(
                      currentVersion: update.currentVersion,
                      newVersion: update.manifest?.version.toString() ?? '',
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsetsDirectional.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: t.accentSoft,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: t.accent.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        'حزمة التحديث الكاملة$sizeText — سيتم التحميل والتثبيت تلقائياً',
                        textAlign: TextAlign.center,
                        style: AppTypography.tabular(
                          TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: t.textPrimary,
                          ),
                        ),
                      ),
                    ),
                    if (update.activeSessionsCount > 0) ...<Widget>[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsetsDirectional.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: t.infoSoft,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: t.info.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Text(
                          'يوجد ${update.activeSessionsCount} جلسة/فاتورة مفتوحة — سيتم حفظها تلقائياً ومتابعة العدادات بعد التحديث.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: t.info,
                          ),
                        ),
                      ),
                    ],
                    if (downloading) ...<Widget>[
                      const SizedBox(height: 12),
                      DesktopUpdateProgressPanel(update: update),
                    ],
                    if (update.errorMessage != null) ...<Widget>[
                      const SizedBox(height: 10),
                      Text(
                        update.errorMessage!,
                        style: TextStyle(
                          color: t.danger,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: 16,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: t.surfaceElevated,
                  border: Border(top: BorderSide(color: t.borderSubtle)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    if (downloading)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: t.danger,
                          side: BorderSide(
                            color: t.danger.withValues(alpha: 0.45),
                          ),
                        ),
                        onPressed: () =>
                            ref.read(updateProvider.notifier).cancelDownload(),
                        icon: AppIcons.build(
                          AppIcons.close,
                          size: 15,
                          color: t.danger,
                        ),
                        label: const Text('إلغاء التحديث'),
                      )
                    else if (!isForced)
                      OutlinedButton(
                        onPressed: () {
                          ref.read(updateProvider.notifier).deferAfterShift();
                          Navigator.of(context).pop();
                        },
                        child: const Text('لاحقاً'),
                      )
                    else
                      const SizedBox.shrink(),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: isForced ? t.danger : t.accent,
                        foregroundColor: isForced ? cs.onError : t.onAccent,
                        padding: const EdgeInsetsDirectional.symmetric(
                          horizontal: 18,
                          vertical: 11,
                        ),
                      ),
                      onPressed: downloading
                          ? null
                          : () => _downloadAndInstall(context, ref),
                      icon: AppIcons.build(
                        ready ? AppIcons.check : AppIcons.download,
                        size: 16,
                        color: isForced ? cs.onError : t.onAccent,
                      ),
                      label: Text(
                        ready
                            ? 'تثبيت التحديث الآن'
                            : (downloading
                                  ? 'جارٍ التحميل...'
                                  : 'تحميل وتثبيت الآن'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
