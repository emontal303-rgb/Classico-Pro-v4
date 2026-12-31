import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/updates/update_controller.dart';
import 'package:classico_pro/core/updates/update_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
                      'يوجد ${update.activeSessionsCount} جلسة/فاتورة مفتوحة — يمكنك التأجيل لما بعد الوردية.',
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
                              await ref.read(updateProvider.notifier).installNow();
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
