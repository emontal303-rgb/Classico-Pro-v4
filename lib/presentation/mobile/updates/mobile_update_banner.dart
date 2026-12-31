import 'dart:async';

import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/core/updates/update_controller.dart';
import 'package:classico_pro/core/updates/update_models.dart';
import 'package:classico_pro/presentation/mobile/updates/mobile_update_prompt_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Touch-friendly mobile banner (`>=48dp` actions) for deferred-safe APK updates.
class MobileUpdateBanner extends ConsumerWidget {
  const MobileUpdateBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<UpdateState>(updateProvider, (UpdateState? prev, UpdateState next) {
      final String? ver = next.manifest?.version.toString();
      if (next.phase == UpdatePhase.available &&
          ver != null &&
          ver.isNotEmpty &&
          MobileUpdatePromptSheet.lastPromptedVersion != ver &&
          !next.bannerDismissed) {
        MobileUpdatePromptSheet.lastPromptedVersion = ver;
        WidgetsBinding.instance.addPostFrameCallback((Duration _) {
          if (context.mounted) {
            unawaited(MobileUpdatePromptSheet.show(context, force: next.isForced));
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

    return Semantics(
      liveRegion: true,
      child: Material(
        color: tokens.surface,
        child: Container(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 14, 8),
          decoration: BoxDecoration(
            color: bg,
            border: Border(bottom: BorderSide(color: accent)),
          ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                AppIcons.build(
                  update.isForced ? AppIcons.shieldWarning : AppIcons.download,
                  size: 18,
                  color: accent,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    update.statusMessage ??
                        'يتوفر تحديث جديد ${update.manifest?.version ?? ''}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
            if (update.phase == UpdatePhase.downloading) ...<Widget>[
              const SizedBox(height: 6),
              LinearProgressIndicator(
                value: update.progress,
                semanticsLabel: 'تقدم تنزيل التحديث',
                semanticsValue: update.progress == null
                    ? null
                    : '${(update.progress! * 100).round()}%',
              ),
            ],
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: <Widget>[
                if (update.phase == UpdatePhase.available)
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: FilledButton(
                      onPressed: () => unawaited(
                        ref.read(updateProvider.notifier).downloadAvailable(),
                      ),
                      child: const Text('تنزيل التحديث'),
                    ),
                  ),
                if (update.phase == UpdatePhase.readyToInstall)
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: FilledButton(
                      onPressed: () async {
                        final UpdateInstallOutcome outcome = await ref
                            .read(updateProvider.notifier)
                            .installNow();
                        if (!context.mounted) return;
                        if (outcome ==
                            UpdateInstallOutcome.deferredActiveSessions) {
                          ref.read(toastProvider.notifier).warning(
                            'توجد جلسات نشطة — تم تأجيل التثبيت لما بعد الوردية.',
                          );
                        }
                      },
                      child: const Text('تثبيت الآن'),
                    ),
                  ),
                if (update.phase == UpdatePhase.downloading)
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: TextButton(
                      style: TextButton.styleFrom(foregroundColor: accent),
                      onPressed: () =>
                          ref.read(updateProvider.notifier).cancelDownload(),
                      child: const Text('إلغاء'),
                    ),
                  ),
                if (update.phase == UpdatePhase.failed)
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: FilledButton(
                      onPressed: () => unawaited(
                        update.manifest != null && update.targetAsset != null
                            ? ref.read(updateProvider.notifier).downloadAvailable()
                            : ref.read(updateProvider.notifier).checkNow(),
                      ),
                      child: const Text('إعادة المحاولة'),
                    ),
                  ),
                if (!update.isForced && update.phase != UpdatePhase.installing)
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: TextButton(
                      style: TextButton.styleFrom(foregroundColor: accent),
                      onPressed: () =>
                          ref.read(updateProvider.notifier).deferAfterShift(),
                      child: const Text('لاحقاً بعد الوردية'),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
    );
  }
}

/// Touch-friendly update-check card embedded inside `MobileSystemTab`.
class MobileUpdateCard extends ConsumerWidget {
  const MobileUpdateCard({super.key});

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
      margin: const EdgeInsetsDirectional.only(top: 10),
      padding: const EdgeInsetsDirectional.all(12),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              AppIcons.build(AppIcons.download, size: 18, color: tokens.accent),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'تحديث التطبيق',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  'v$version',
                  style: AppTypography.tabular(
                    TextStyle(
                      color: tokens.textSecondary,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (update.errorMessage != null || update.statusMessage != null) ...<
            Widget
          >[
            const SizedBox(height: 6),
            Text(
              update.errorMessage ?? update.statusMessage!,
              style: TextStyle(
                fontSize: 12,
                color: update.errorMessage != null
                    ? tokens.danger
                    : tokens.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: OutlinedButton.icon(
                  onPressed: busy
                      ? null
                      : () => unawaited(() async {
                          MobileUpdatePromptSheet.lastPromptedVersion = null;
                          await ref.read(updateProvider.notifier).checkNow();
                          if (!context.mounted) return;
                          final UpdateState after = ref.read(updateProvider);
                          if (after.phase == UpdatePhase.available ||
                              after.phase == UpdatePhase.readyToInstall) {
                            await MobileUpdatePromptSheet.show(
                              context,
                              force: after.isForced,
                            );
                          }
                        }()),
                  icon: AppIcons.build(AppIcons.refresh, size: 18),
                  label: const Text('فحص التحديثات الآن'),
                ),
              ),
              if (update.phase == UpdatePhase.available)
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: FilledButton.icon(
                    onPressed: () => unawaited(
                      ref.read(updateProvider.notifier).downloadAvailable(),
                    ),
                    icon: AppIcons.build(AppIcons.download, size: 18, color: tokens.onAccent),
                    label: Text('تنزيل ${update.manifest?.version ?? ''}'),
                  ),
                ),
              if (update.phase == UpdatePhase.readyToInstall ||
                  (update.phase == UpdatePhase.deferred &&
                      update.downloadedFilePath != null))
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: FilledButton(
                    onPressed: busy
                        ? null
                        : () async {
                            final UpdateInstallOutcome res = await ref
                                .read(updateProvider.notifier)
                                .installNow();
                            if (!context.mounted) return;
                            if (res == UpdateInstallOutcome.deferredActiveSessions) {
                              ref.read(toastProvider.notifier).warning(
                                'توجد جلسات أو فواتير صالة مفتوحة — تم التأجيل لما بعد الوردية.',
                              );
                            }
                          },
                    child: const Text('تثبيت الآن'),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
