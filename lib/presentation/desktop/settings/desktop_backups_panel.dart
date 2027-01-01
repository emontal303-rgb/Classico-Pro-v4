import 'package:classico_pro/core/backup/backup_models.dart';
import 'package:classico_pro/core/backup/backups_list_controller.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/settings/system_admin_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/presentation/desktop/settings/desktop_import_backup_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

/// Unified Desktop Backup & Recovery Center:
/// - Right (RTL start): Local backups (`.cbk.gz`) with save/import buttons & latest 5.
/// - Left (RTL end): Cloud backups (Supabase `tenant-backups`) with upload/refresh & latest 5.
class DesktopBackupsPanel extends ConsumerStatefulWidget {
  const DesktopBackupsPanel({super.key, required this.canWrite});
  final bool canWrite;

  static const int maxVisibleItems = 5;

  @override
  ConsumerState<DesktopBackupsPanel> createState() =>
      _DesktopBackupsPanelState();
}

class _DesktopBackupsPanelState extends ConsumerState<DesktopBackupsPanel> {
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(
      () => ref.read(backupsListProvider.notifier).refresh(),
    );
  }

  String _fmtDate(DateTime dt) {
    final DateTime l = dt.toLocal();
    return '${l.year}-${l.month.toString().padLeft(2, '0')}-${l.day.toString().padLeft(2, '0')} '
        '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
  }

  String _fmtSize(int bytes) =>
      bytes >= 1024 * 1024
          ? '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB'
          : '${(bytes / 1024).toStringAsFixed(1)} KB';

  String _tierLabel(BackupTier tier) => switch (tier) {
    BackupTier.hourly => 'ساعة',
    BackupTier.daily => 'يومية',
    BackupTier.weekly => 'أسبوعية',
    BackupTier.monthly => 'شهرية',
    BackupTier.snapshot => 'لقطة أمان',
  };

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final BackupsListState st = ref.watch(backupsListProvider);
    final bool sysBusy = ref.watch(systemAdminProvider).isBusy;
    final bool busy = st.isBusy || sysBusy;
    final Color accentFg = tokens.isDark ? tokens.accent : tokens.accentStrong;

    return Container(
      padding: const EdgeInsetsDirectional.all(14),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              AppIcons.build(AppIcons.database, size: 20, color: accentFg),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'مركز النسخ الاحتياطي والاستعادة',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: (st.isLoading || busy)
                    ? null
                    : () => ref.read(backupsListProvider.notifier).refresh(),
                icon: AppIcons.build(AppIcons.refresh, size: 15),
                label: const Text('تحديث'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (st.isLoading)
            const Padding(
              padding: EdgeInsetsDirectional.symmetric(vertical: 20),
              child: Center(child: CircularProgressIndicator()),
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                // RTL Start (Right): Local Backups
                Expanded(
                  child: _BackupColumnCard(
                    title: 'النسخ الاحتياطي المحلي',
                    badge: 'على هذا الجهاز · ${st.localItems.length}',
                    subtitle: 'حفظ واستعادة سريعة بدون إنترنت (.cbk.gz)',
                    icon: AppIcons.hardDrive,
                    color: tokens.success,
                    actions: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(backgroundColor: tokens.success, foregroundColor: tokens.canvas),
                              onPressed: (!widget.canWrite || busy)
                                  ? null
                                  : () async {
                                      await ref.read(systemAdminProvider.notifier).createLocalBackupNow();
                                      if (mounted) await ref.read(backupsListProvider.notifier).refresh();
                                    },
                              icon: AppIcons.build(AppIcons.download, size: 15, color: tokens.canvas),
                              label: const FittedBox(fit: BoxFit.scaleDown, child: Text('حفظ نسخة محلية', maxLines: 1)),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: DesktopSaveBackupToPathButton(enabled: widget.canWrite && !busy)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SizedBox(width: double.infinity, child: DesktopImportBackupButton(enabled: widget.canWrite && !busy)),
                    ],
                    emptyText: 'لا توجد نسخ محلية محفوظة بعد.',
                    children: st.localItems
                        .take(DesktopBackupsPanel.maxVisibleItems)
                        .map(
                          (e) => _BackupRowTile(
                            title: _tierLabel(e.manifest.tier),
                            subtitle:
                                '${_fmtDate(e.manifest.createdAtUtc)} · ${_fmtSize(e.file.lengthSync())} · ${e.manifest.operationalRecordCount} سجل',
                            fileName: p.basename(e.file.path),
                            accent: tokens.success,
                            busy: busy || !widget.canWrite,
                            onRestore: () => _confirmRestore(
                              'استعادة نسخة محلية',
                              p.basename(e.file.path),
                              () => ref.read(backupsListProvider.notifier).restoreLocalBackup(e.file),
                            ),
                          ),
                        )
                        .toList(growable: false),
                  ),
                ),
                const SizedBox(width: 12),
                // RTL End (Left): Cloud Backups
                Expanded(
                  child: _BackupColumnCard(
                    title: 'النسخ الاحتياطي السحابي',
                    badge: 'Supabase · ${st.cloudItems.length}',
                    subtitle: 'حفظ مشفّر خاص بالمكان للوصول من أي جهاز',
                    icon: AppIcons.syncCloud,
                    color: tokens.info,
                    actions: <Widget>[
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: tokens.info,
                          foregroundColor: tokens.canvas,
                        ),
                        onPressed: (!widget.canWrite || busy)
                            ? null
                            : () => ref.read(backupsListProvider.notifier).uploadCloudBackupNow(),
                        icon: AppIcons.build(AppIcons.cloudArrowUp, size: 15, color: tokens.canvas),
                        label: const Text('حفظ نسخة سحابية'),
                      ),
                    ],
                    emptyText: st.cloudMessage ?? 'لا توجد نسخ سحابية مرفوعة بعد.',
                    children: st.cloudItems
                        .take(DesktopBackupsPanel.maxVisibleItems)
                        .map(
                          (e) => _BackupRowTile(
                            title: _tierLabel(e.tier),
                            subtitle: '${_fmtDate(e.createdAtUtc)} · ${_fmtSize(e.sizeBytes)}',
                            fileName: p.basename(e.objectKey),
                            accent: tokens.info,
                            busy: busy || !widget.canWrite,
                            onRestore: () => _confirmRestore(
                              'استعادة نسخة سحابية',
                              p.basename(e.objectKey),
                              () => ref.read(backupsListProvider.notifier).restoreCloudBackup(e),
                            ),
                          ),
                        )
                        .toList(growable: false),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _confirmRestore(
    String title,
    String fileName,
    Future<void> Function() action,
  ) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text(title),
        content: Text('سيتم أخذ لقطة أمان تلقائياً قبل استعادة «$fileName». هل تريد المتابعة؟'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('استعادة')),
        ],
      ),
    );
    if (ok == true) await action();
  }
}

class _BackupColumnCard extends StatelessWidget {
  const _BackupColumnCard({
    required this.title,
    required this.badge,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.actions,
    required this.emptyText,
    required this.children,
  });

  final String title;
  final String badge;
  final String subtitle;
  final AppIcon icon;
  final Color color;
  final List<Widget> actions;
  final String emptyText;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    return Container(
      padding: const EdgeInsetsDirectional.all(12),
      decoration: BoxDecoration(
        color: tokens.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(child: AppIcons.build(icon, size: 19, color: color)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(title, style: TextStyle(fontWeight: FontWeight.w800, color: color)),
                    Text(subtitle, style: TextStyle(fontSize: 11.5, color: tokens.textMuted)),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  badge,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: actions,
          ),
          const SizedBox(height: 10),
          Divider(color: tokens.borderSubtle, height: 1),
          const SizedBox(height: 8),
          if (children.isEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.symmetric(vertical: 14),
              child: Text(
                emptyText,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: tokens.textSecondary),
              ),
            )
          else
            ...children,
        ],
      ),
    );
  }
}

class _BackupRowTile extends StatelessWidget {
  const _BackupRowTile({
    required this.title,
    required this.subtitle,
    required this.fileName,
    required this.accent,
    required this.busy,
    required this.onRestore,
  });

  final String title;
  final String subtitle;
  final String fileName;
  final Color accent;
  final bool busy;
  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    return Tooltip(
      message: fileName,
      child: Container(
        margin: const EdgeInsetsDirectional.only(bottom: 6),
        padding: const EdgeInsetsDirectional.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: tokens.surface,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: tokens.borderSubtle),
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.tabular(
                      TextStyle(fontSize: 11.5, color: tokens.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: accent,
                side: BorderSide(color: accent.withValues(alpha: 0.45)),
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 12),
                minimumSize: const Size(0, 34),
              ),
              onPressed: busy ? null : onRestore,
              child: const Text('استعادة'),
            ),
          ],
        ),
      ),
    );
  }
}
