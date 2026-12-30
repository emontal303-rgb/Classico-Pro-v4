import 'dart:async';

import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/sync/sync_controller.dart';
import 'package:classico_pro/core/sync/sync_models.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/connectivity_service.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/mobile/theme/mobile_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Touch-first Android Mobile bottom sheet for `SyncQueueEngine`, Realtime
/// status, and dead-letter queue (`needs_review`) management.
class MobileSyncCenterSheet extends ConsumerWidget {
  const MobileSyncCenterSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext _) => const MobileSyncCenterSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = AppTokens.of(context);
    final MobileDesignSystem ms = MobileDesignSystem.of(context);
    final SyncStatusSnapshot sync = ref.watch(syncProvider);
    final ConnectionSnapshot conn = ref.watch(connectivityProvider);

    final Color connColor = switch (conn.kind) {
      ConnectionStatusKind.online => tokens.success,
      ConnectionStatusKind.weak => tokens.warning,
      ConnectionStatusKind.offline => tokens.danger,
      ConnectionStatusKind.checking => tokens.textMuted,
    };

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.82,
        ),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: tokens.borderSubtle,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  AppIcons.build(
                    AppIcons.syncCloud,
                    size: 24,
                    color: tokens.accent,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'حالة المزامنة',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'إغلاق',
                    constraints: BoxConstraints(
                      minWidth: ms.minTouchTarget,
                      minHeight: ms.minTouchTarget,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: AppIcons.build(
                      AppIcons.close,
                      size: 20,
                      color: tokens.textSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  _StatusChip(label: conn.arabicLabel, color: connColor),
                  _StatusChip(
                    label: sync.realtimeConnected ? 'بث لحظي متصل' : 'بث متوقف',
                    color: sync.realtimeConnected
                        ? tokens.success
                        : tokens.textMuted,
                  ),
                  _StatusChip(
                    label: 'معلّق: ${sync.queuedTotal}',
                    color: sync.queuedTotal > 0
                        ? tokens.warning
                        : tokens.success,
                  ),
                  _StatusChip(
                    label: 'للمراجعة: ${sync.needsReviewCount}',
                    color: sync.needsReviewCount > 0
                        ? tokens.danger
                        : tokens.success,
                  ),
                ],
              ),
              if (sync.isSyncing) ...<Widget>[
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  value: sync.progressFraction,
                  color: tokens.accent,
                  backgroundColor: tokens.surfaceHeader,
                ),
              ],
              if (sync.lastError != null) ...<Widget>[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsetsDirectional.all(12),
                  decoration: BoxDecoration(
                    color: tokens.surfaceElevated,
                    borderRadius: BorderRadius.circular(ms.cardRadius),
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
                  Expanded(
                    child: Text(
                      'عمليات تحتاج مراجعة',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  if (sync.deadLetterItems.isNotEmpty)
                    TextButton.icon(
                      onPressed: () => unawaited(_exportJson(ref)),
                      icon: AppIcons.build(
                        AppIcons.exportData,
                        size: 16,
                        color: tokens.accent,
                      ),
                      label: const Text('تصدير'),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Flexible(
                child: sync.deadLetterItems.isEmpty
                    ? Container(
                        padding: const EdgeInsetsDirectional.all(20),
                        decoration: BoxDecoration(
                          color: tokens.surfaceElevated,
                          borderRadius: BorderRadius.circular(ms.cardRadius),
                          border: Border.all(color: tokens.borderSubtle),
                        ),
                        child: Text(
                          'لا توجد عمليات متعثرة.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        itemCount: sync.deadLetterItems.length,
                        separatorBuilder: (BuildContext _, int _) =>
                            const SizedBox(height: 8),
                        itemBuilder: (BuildContext context, int i) {
                          final SyncDeadLetterItem item =
                              sync.deadLetterItems[i];
                          return Container(
                            padding: const EdgeInsetsDirectional.all(12),
                            decoration: BoxDecoration(
                              color: tokens.surfaceElevated,
                              borderRadius: BorderRadius.circular(ms.cardRadius),
                              border: Border.all(color: tokens.borderSubtle),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                Text(
                                  '\u2066${item.entityType} · ${item.operation}\u2069',
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  item.lastError,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                const SizedBox(height: 8),
                                SizedBox(
                                  height: ms.minTouchTarget,
                                  child: OutlinedButton(
                                    onPressed: () => unawaited(
                                      ref
                                          .read(syncProvider.notifier)
                                          .retryDeadLetter(item.mutationId),
                                    ),
                                    child: const Text('إعادة المحاولة'),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: ms.minTouchTarget,
                child: FilledButton.icon(
                  onPressed: sync.isSyncing
                      ? null
                      : () => unawaited(
                          ref.read(syncProvider.notifier).syncNow(),
                        ),
                  icon: AppIcons.build(
                    AppIcons.refresh,
                    size: 18,
                    color: tokens.onAccent,
                  ),
                  label: const Text('مزامنة الآن'),
                ),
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
        .success('تم نسخ العمليات المتعثرة إلى الحافظة.');
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    return Container(
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: 10,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: tokens.surfaceElevated,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color),
      ),
      child: Text(
        label,
        style: AppTypography.tabular(
          Theme.of(context).textTheme.labelSmall ??
              const TextStyle(fontSize: 12),
        ).copyWith(color: color, fontWeight: FontWeight.w700),
      ),
    );
  }
}
