import 'dart:async';

import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/updates/update_controller.dart';
import 'package:classico_pro/core/updates/update_models.dart';
import 'package:classico_pro/presentation/desktop/updates/desktop_update_prompt_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Non-intrusive Desktop banner surfaced when an update is available,
/// downloading, or ready to install. Never forces restart during active rooms.
class DesktopUpdateBanner extends ConsumerWidget {
  const DesktopUpdateBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<UpdateState>(updateProvider, (UpdateState? prev, UpdateState next) {
      final String? ver = next.manifest?.version.toString();
      if (next.phase == UpdatePhase.available &&
          ver != null &&
          ver.isNotEmpty &&
          DesktopUpdatePromptDialog.lastPromptedVersion != ver &&
          !next.bannerDismissed) {
        DesktopUpdatePromptDialog.lastPromptedVersion = ver;
        WidgetsBinding.instance.addPostFrameCallback((Duration _) {
          if (context.mounted) {
            unawaited(DesktopUpdatePromptDialog.show(context, force: next.isForced));
          }
        });
      }
    });
    final UpdateState update = ref.watch(updateProvider);
    if (!update.shouldShowBanner) return const SizedBox.shrink();

    final AppTokens tokens = AppTokens.of(context);
    final Color accent = update.isForced
        ? tokens.danger
        : (tokens.isDark ? tokens.accent : tokens.accentStrong);
    final Color bg = update.isForced ? tokens.dangerSoft : tokens.accentSoft;
    final String versionLabel = update.manifest?.version.toString() ?? '';

    return Semantics(
      liveRegion: true,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Container(
            margin: const EdgeInsetsDirectional.fromSTEB(16, 6, 16, 8),
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 14,
              vertical: 10,
            ),
            decoration: BoxDecoration(
              color: tokens.surfaceElevated,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: accent.withValues(alpha: 0.55), width: 1.2),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: tokens.shadowSoft,
                  blurRadius: 20,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              children: <Widget>[
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Center(
                    child: AppIcons.build(
                      update.isForced ? AppIcons.shieldWarning : AppIcons.download,
                      size: 18,
                      color: accent,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        update.statusMessage ?? 'يتوفر تحديث جديد $versionLabel',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: tokens.textPrimary,
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                      if (update.phase == UpdatePhase.downloading) ...<Widget>[
                        const SizedBox(height: 5),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: update.progress,
                            minHeight: 6,
                            semanticsLabel: 'تقدم تنزيل التحديث',
                            semanticsValue: update.progress == null
                                ? null
                                : '${(update.progress! * 100).round()}%',
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                if (update.phase == UpdatePhase.available)
                  FilledButton(
                    onPressed: () =>
                        unawaited(ref.read(updateProvider.notifier).downloadAvailable()),
                    child: const Text('تنزيل التحديث'),
                  ),
                if (update.phase == UpdatePhase.readyToInstall)
                  FilledButton(
                    onPressed: () => unawaited(_handleInstall(context, ref, update)),
                    child: const Text('تثبيت الآن'),
                  ),
                if (update.phase == UpdatePhase.downloading)
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: accent),
                    onPressed: () =>
                        ref.read(updateProvider.notifier).cancelDownload(),
                    child: const Text('إلغاء'),
                  ),
                if (update.phase == UpdatePhase.failed)
                  FilledButton(
                    onPressed: () => unawaited(
                      update.manifest != null && update.targetAsset != null
                          ? ref.read(updateProvider.notifier).downloadAvailable()
                          : ref.read(updateProvider.notifier).checkNow(),
                    ),
                    child: const Text('إعادة المحاولة'),
                  ),
                if (!update.isForced && update.phase != UpdatePhase.installing) ...<
                  Widget
                >[
                  const SizedBox(width: 6),
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: tokens.textSecondary),
                    onPressed: () =>
                        ref.read(updateProvider.notifier).deferAfterShift(),
                    child: const Text('لاحقاً'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _handleInstall(
    BuildContext context,
    WidgetRef ref,
    UpdateState update,
  ) async {
    await runDesktopInstallWithConfirm(context, ref);
  }
}

/// Compact update-check card embedded inside `DesktopSystemTab`.
class DesktopUpdateCard extends ConsumerWidget {
  const DesktopUpdateCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = AppTokens.of(context);
    final UpdateState update = ref.watch(updateProvider);
    final String version = ref
        .watch(appVersionProvider)
        .maybeWhen(data: (String v) => v, orElse: () => update.currentVersion);
    final bool busy =
        update.phase == UpdatePhase.checking ||
        update.phase == UpdatePhase.downloading ||
        update.phase == UpdatePhase.installing;

    return Container(
      padding: const EdgeInsetsDirectional.all(14),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              AppIcons.build(AppIcons.download, size: 18, color: tokens.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'تحديثات البرنامج',
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Container(
                  padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.accentSoft,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: tokens.accent.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: tokens.accent,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'v$version',
                        style: AppTypography.tabular(
                          TextStyle(
                            color: tokens.isDark
                                ? tokens.accent
                                : tokens.accentStrong,
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            update.errorMessage ??
                update.statusMessage ??
                'يفحص تلقائياً عن أحدث إصدار كل 6 ساعات للحفاظ على استقرار النظام.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: update.errorMessage != null
                  ? tokens.danger
                  : tokens.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              OutlinedButton.icon(
                onPressed: busy
                    ? null
                    : () => unawaited(() async {
                        DesktopUpdatePromptDialog.lastPromptedVersion = null;
                        await ref.read(updateProvider.notifier).checkNow();
                        if (!context.mounted) return;
                        final UpdateState after = ref.read(updateProvider);
                        if (after.phase == UpdatePhase.available ||
                            after.phase == UpdatePhase.readyToInstall) {
                          await DesktopUpdatePromptDialog.show(
                            context,
                            force: after.isForced,
                          );
                        }
                      }()),
                icon: AppIcons.build(AppIcons.refresh, size: 16),
                label: Text(
                  update.phase == UpdatePhase.checking
                      ? 'جاري الفحص...'
                      : 'فحص التحديثات الآن',
                ),
              ),
              if (update.phase == UpdatePhase.available)
                FilledButton.icon(
                  onPressed: () => unawaited(
                    ref.read(updateProvider.notifier).downloadAvailable(),
                  ),
                  icon: AppIcons.build(
                    AppIcons.download,
                    size: 16,
                    color: tokens.onAccent,
                  ),
                  label: Text('تنزيل ${update.manifest?.version ?? ''}'),
                ),
              if (update.phase == UpdatePhase.readyToInstall ||
                  (update.phase == UpdatePhase.deferred &&
                      update.downloadedFilePath != null))
                FilledButton(
                  onPressed: busy
                      ? null
                      : () => unawaited(runDesktopInstallWithConfirm(context, ref)),
                  child: const Text('تثبيت الآن'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
