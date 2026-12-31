import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/core/updates/update_controller.dart';
import 'package:classico_pro/core/updates/update_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Runs update installation safely on Android. When active sessions or open
/// lounge invoices exist, opens a touch-friendly confirmation sheet explaining
/// that WAL flush + pre-update snapshot keep all live timers and orders intact.
Future<void> runMobileInstallWithConfirm(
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
  final bool? confirmed = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    backgroundColor: t.surfaceElevated,
    builder: (BuildContext ctx) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                AppIcons.build(AppIcons.shieldWarning, size: 22, color: t.warning),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'حفظ المعاملات المفتوحة والتحديث؟',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'يوجد حالياً $count جلسة/فاتورة مفتوحة.\n'
              'سيتم حفظ جميع البيانات وتفريغ سجل SQLite (WAL) وأخذ نسخة أمان تلقائية '
              'قبل التثبيت، وستستمر عدادات الأجهزة والفواتير المفتوحة من نفس اللحظة بعد إعادة الفتح.',
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 50,
              child: FilledButton.icon(
                onPressed: () => Navigator.of(ctx).pop(true),
                icon: AppIcons.build(AppIcons.check, size: 18, color: t.onAccent),
                label: const Text('حفظ وتثبيت الآن'),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 48,
              child: OutlinedButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('لاحقاً'),
              ),
            ),
          ],
        ),
      ),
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

/// Touch-first Android update prompt Bottom Sheet (`>= 48dp` actions)
/// showing version transition, release notes, download progress, and safe
/// `تنزيل وتحديث الآن` / `لاحقاً`.
class MobileUpdatePromptSheet extends ConsumerWidget {
  const MobileUpdatePromptSheet({super.key});

  static bool _isOpen = false;
  static String? lastPromptedVersion;

  static Future<void> show(BuildContext context, {bool force = false}) async {
    if (_isOpen) return;
    _isOpen = true;
    try {
      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: !force,
        isScrollControlled: true,
        isDismissible: !force,
        enableDrag: !force,
        backgroundColor: Colors.transparent,
        builder: (BuildContext _) => const MobileUpdatePromptSheet(),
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
      child: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 14, 20, 22),
          decoration: BoxDecoration(
            color: t.surfaceElevated,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(color: accent.withValues(alpha: 0.45)),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        color: softBg,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: AppIcons.build(AppIcons.cloudArrowDown, size: 26, color: accent),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            isForced ? 'تحديث أمني إلزامي' : 'يتوفر تحديث جديد!',
                            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              'v${update.currentVersion} → v${m?.version ?? ''}',
                              style: AppTypography.tabular(
                                TextStyle(fontSize: 13.5, color: accent, fontWeight: FontWeight.w800),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (m != null && m.releaseNotes.trim().isNotEmpty) ...<Widget>[
                  Container(
                    constraints: const BoxConstraints(maxHeight: 160),
                    padding: const EdgeInsetsDirectional.all(12),
                    decoration: BoxDecoration(
                      color: t.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: t.borderSubtle),
                    ),
                    child: SingleChildScrollView(
                      child: Text(m.releaseNotes.trim(), style: Theme.of(context).textTheme.bodyMedium),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (update.activeSessionsCount > 0)
                  Container(
                    margin: const EdgeInsetsDirectional.only(bottom: 12),
                    padding: const EdgeInsetsDirectional.all(10),
                    decoration: BoxDecoration(
                      color: t.warningSoft,
                      borderRadius: BorderRadius.circular(12),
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
                SizedBox(
                  height: 52,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: isForced ? Theme.of(context).colorScheme.onError : t.onAccent,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: downloading
                        ? null
                        : () async {
                            if (ready) {
                              await runMobileInstallWithConfirm(context, ref);
                            } else {
                              await ref.read(updateProvider.notifier).downloadAvailable();
                            }
                          },
                    icon: AppIcons.build(
                      ready ? AppIcons.check : AppIcons.cloudArrowDown,
                      size: 20,
                      color: isForced ? Theme.of(context).colorScheme.onError : t.onAccent,
                    ),
                    label: Text(
                      ready
                          ? 'تثبيت التحديث الآن'
                          : (downloading ? 'جارٍ التنزيل...' : 'تنزيل وتحديث الآن'),
                    ),
                  ),
                ),
                if (!isForced) ...<Widget>[
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 48,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: () {
                        ref.read(updateProvider.notifier).deferAfterShift();
                        Navigator.of(context).pop();
                      },
                      child: Text(downloading ? 'إخفاء' : 'لاحقاً'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
