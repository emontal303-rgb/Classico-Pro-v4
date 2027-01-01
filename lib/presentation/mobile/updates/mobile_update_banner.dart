import 'dart:async';

import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/updates/update_controller.dart';
import 'package:classico_pro/core/updates/update_models.dart';
import 'package:classico_pro/presentation/mobile/updates/mobile_update_prompt_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Auto-update listener mounted in the Mobile shell.
///
/// Renders zero bottom bars or floating strips; opens the centered
/// Count-Marble-style [MobileUpdatePromptSheet] automatically when available.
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
            unawaited(
              MobileUpdatePromptSheet.show(context, force: next.isForced),
            );
          }
        });
      }
    });
    return const SizedBox.shrink();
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
              if (update.phase == UpdatePhase.available ||
                  update.phase == UpdatePhase.downloading)
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: FilledButton.icon(
                    onPressed: () => unawaited(
                      MobileUpdatePromptSheet.show(
                        context,
                        force: update.isForced,
                      ),
                    ),
                    icon: AppIcons.build(
                      AppIcons.download,
                      size: 18,
                      color: tokens.onAccent,
                    ),
                    label: Text(
                      update.phase == UpdatePhase.downloading
                          ? 'عرض التقدم'
                          : 'تنزيل ${update.manifest?.version ?? ''}',
                    ),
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
                        : () => unawaited(
                            runMobileInstallWithConfirm(context, ref),
                          ),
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
