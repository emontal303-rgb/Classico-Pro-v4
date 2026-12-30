import 'dart:async';

import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/sync/sync_controller.dart';
import 'package:classico_pro/core/sync/sync_models.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/connectivity_service.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/desktop/theme/desktop_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Windows Desktop Command-Center modal for inspecting `SyncQueueEngine`,
/// Realtime private-channel health, and the dead-letter queue (`needs_review`).
class DesktopSyncCenterDialog extends ConsumerWidget {
  const DesktopSyncCenterDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (BuildContext _) => const DesktopSyncCenterDialog(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = AppTokens.of(context);
    final DesktopDesignSystem ds = DesktopDesignSystem.of(context);
    final SyncStatusSnapshot sync = ref.watch(syncProvider);
    final ConnectionSnapshot conn = ref.watch(connectivityProvider);
    final double? progress = sync.progressFraction;

    final Color connColor = switch (conn.kind) {
      ConnectionStatusKind.online => tokens.success,
      ConnectionStatusKind.weak => tokens.warning,
      ConnectionStatusKind.offline => tokens.danger,
      ConnectionStatusKind.checking => tokens.textMuted,
    };

    return Dialog(
      backgroundColor: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(ds.cardRadius),
        side: BorderSide(color: tokens.borderSubtle),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsetsDirectional.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  AppIcons.build(
                    AppIcons.syncCloud,
                    size: 22,
                    color: tokens.accent,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'مركز حالة المزامنة والسحابة',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: 'إغلاق',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: AppIcons.build(
                      AppIcons.close,
                      size: 18,
                      color: tokens.textSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  _MetricCard(
                    label: 'الشبكة',
                    value: conn.arabicLabel,
                    accent: connColor,
                  ),
                  const SizedBox(width: 8),
                  _MetricCard(
                    label: 'البث اللحظي',
                    value: sync.realtimeConnected ? 'متصل' : 'غير متصل',
                    accent: sync.realtimeConnected
                        ? tokens.success
                        : tokens.textMuted,
                  ),
                  const SizedBox(width: 8),
                  _MetricCard(
                    label: 'عمليات معلّقة',
                    value: '${sync.queuedTotal}',
                    accent: sync.queuedTotal > 0
                        ? tokens.warning
                        : tokens.success,
                  ),
                  const SizedBox(width: 8),
                  _MetricCard(
                    label: 'للمراجعة',
                    value: '${sync.needsReviewCount}',
                    accent: sync.needsReviewCount > 0
                        ? tokens.danger
                        : tokens.success,
                  ),
                ],
              ),
              if (sync.isSyncing) ...<Widget>[
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  value: progress,
                  color: tokens.accent,
                  backgroundColor: tokens.surfaceHeader,
                ),
              ],
              if (sync.lastError != null) ...<Widget>[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsetsDirectional.all(10),
                  decoration: BoxDecoration(
                    color: tokens.surfaceElevated,
                    borderRadius: BorderRadius.circular(ds.controlRadius),
                    border: Border.all(color: tokens.warning),
                  ),
                  child: Text(
                    sync.lastError!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: <Widget>[
                  Text(
                    'قائمة المراجعة (Dead-Letter Queue)',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const Spacer(),
                  if (sync.deadLetterItems.isNotEmpty) ...<Widget>[
                    TextButton.icon(
                      onPressed: () => unawaited(_exportJson(ref)),
                      icon: AppIcons.build(
                        AppIcons.exportData,
                        size: 16,
                        color: tokens.accent,
                      ),
                      label: const Text('تصدير آمن'),
                    ),
                    TextButton(
                      onPressed: () => unawaited(
                        ref.read(syncProvider.notifier).retryAllDeadLetters(),
                      ),
                      child: const Text('إعادة الكل'),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Flexible(
                child: Container(
                  decoration: BoxDecoration(
                    color: tokens.surfaceElevated,
                    borderRadius: BorderRadius.circular(ds.controlRadius),
                    border: Border.all(color: tokens.borderSubtle),
                  ),
                  child: sync.deadLetterItems.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsetsDirectional.all(20),
                            child: Text(
                              'لا توجد عمليات متعثرة. جميع التعديلات محفوظة بأمان.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          itemCount: sync.deadLetterItems.length,
                          separatorBuilder: (BuildContext _, int _) =>
                              Divider(height: 1, color: tokens.borderSubtle),
                          itemBuilder: (BuildContext context, int i) {
                            final SyncDeadLetterItem item =
                                sync.deadLetterItems[i];
                            return Padding(
                              padding: const EdgeInsetsDirectional.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              child: Row(
                                children: <Widget>[
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Text(
                                          '\u2066${item.entityType} · ${item.operation}\u2069',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color: tokens.textPrimary,
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          item.lastError,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(
                                            context,
                                          ).textTheme.labelSmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  OutlinedButton(
                                    onPressed: () => unawaited(
                                      ref
                                          .read(syncProvider.notifier)
                                          .retryDeadLetter(item.mutationId),
                                    ),
                                    child: const Text('إعادة'),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      sync.lastSyncedAtUtc == null
                          ? 'آخر مزامنة: لم تتم بعد'
                          : 'آخر مزامنة: \u2066${sync.lastSyncedAtUtc!.toIso8601String().substring(11, 19)} UTC\u2069',
                      style: AppTypography.tabular(
                        Theme.of(context).textTheme.labelSmall ??
                            const TextStyle(fontSize: 11),
                      ),
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('إغلاق'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: sync.isSyncing
                        ? null
                        : () => unawaited(
                            ref.read(syncProvider.notifier).syncNow(),
                          ),
                    icon: AppIcons.build(
                      AppIcons.refresh,
                      size: 16,
                      color: tokens.onAccent,
                    ),
                    label: const Text('مزامنة الآن'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _exportJson(WidgetRef ref) async {
    final String jsonText = await ref
        .read(syncProvider.notifier)
        .exportDeadLettersJson();
    await Clipboard.setData(ClipboardData(text: jsonText));
    ref
        .read(toastProvider.notifier)
        .success('تم نسخ سجل العمليات المتعثرة إلى الحافظة.');
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.accent,
  });

  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final DesktopDesignSystem ds = DesktopDesignSystem.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: 10,
          vertical: 8,
        ),
        decoration: BoxDecoration(
          color: tokens.surfaceElevated,
          borderRadius: BorderRadius.circular(ds.controlRadius),
          border: Border.all(color: tokens.borderSubtle),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(label, style: Theme.of(context).textTheme.labelSmall),
            const SizedBox(height: 2),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.tabular(
                Theme.of(context).textTheme.titleSmall ??
                    const TextStyle(fontSize: 13),
              ).copyWith(color: accent, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}
