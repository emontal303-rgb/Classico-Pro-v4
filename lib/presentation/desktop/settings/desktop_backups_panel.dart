import 'package:classico_pro/core/backup/backups_list_controller.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

/// CountMarble-style Desktop panel listing BOTH Cloud (`tenant-backups`) and
/// Local (`.cbk.gz`) backups side-by-side with restore & upload actions.
class DesktopBackupsPanel extends ConsumerStatefulWidget {
  const DesktopBackupsPanel({super.key, required this.canWrite});
  final bool canWrite;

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

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final BackupsListState st = ref.watch(backupsListProvider);
    final Color accentFg = tokens.isDark ? tokens.accent : tokens.accentStrong;

    return Container(
      padding: const EdgeInsetsDirectional.all(16),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  AppIcons.build(AppIcons.cloudArrowUp, size: 20, color: accentFg),
                  const SizedBox(width: 8),
                  Text(
                    'النسخ الاحتياطية المسجلة (السحابة + محلياً)',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                children: <Widget>[
                  OutlinedButton.icon(
                    onPressed: (st.isLoading || st.isBusy)
                        ? null
                        : () => ref.read(backupsListProvider.notifier).refresh(),
                    icon: AppIcons.build(AppIcons.refresh, size: 15),
                    label: const Text('تحديث القوائم'),
                  ),
                  FilledButton.icon(
                    onPressed: (!widget.canWrite || st.isBusy)
                        ? null
                        : () => ref.read(backupsListProvider.notifier).uploadCloudBackupNow(),
                    icon: AppIcons.build(AppIcons.cloudArrowUp, size: 16, color: tokens.onAccent),
                    label: const Text('نسخة سحابية الآن'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (st.isLoading)
            const Padding(
              padding: EdgeInsetsDirectional.symmetric(vertical: 16),
              child: Center(child: CircularProgressIndicator()),
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                // Cloud Backups Column
                Expanded(
                  child: _ColumnBox(
                    title: 'النسخ السحابية (${st.cloudItems.length})',
                    icon: AppIcons.syncCloud,
                    color: tokens.info,
                    emptyText: st.cloudMessage ?? 'لا توجد نسخ سحابية مرفوعة بعد.',
                    children: st.cloudItems
                        .map(
                          (e) => _BackupTile(
                            name: p.basename(e.objectKey),
                            meta: '${_fmtDate(e.createdAtUtc)} · ${_fmtSize(e.sizeBytes)} · ${e.tier.name}',
                            accent: tokens.info,
                            busy: st.isBusy || !widget.canWrite,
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
                const SizedBox(width: 12),
                // Local Backups Column
                Expanded(
                  child: _ColumnBox(
                    title: 'النسخ المحلية (${st.localItems.length})',
                    icon: AppIcons.hardDrive,
                    color: tokens.success,
                    emptyText: 'لا توجد نسخ محلية محفوظة بعد.',
                    children: st.localItems
                        .map(
                          (e) => _BackupTile(
                            name: p.basename(e.file.path),
                            meta:
                                '${_fmtDate(e.manifest.createdAtUtc)} · ${_fmtSize(e.file.lengthSync())} · ${e.manifest.operationalRecordCount} سجل',
                            accent: tokens.success,
                            busy: st.isBusy || !widget.canWrite,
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

class _ColumnBox extends StatelessWidget {
  const _ColumnBox({
    required this.title,
    required this.icon,
    required this.color,
    required this.emptyText,
    required this.children,
  });

  final String title;
  final AppIcon icon;
  final Color color;
  final String emptyText;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    return Container(
      padding: const EdgeInsetsDirectional.all(12),
      decoration: BoxDecoration(
        color: tokens.surfaceElevated,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              AppIcons.build(icon, size: 17, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(fontWeight: FontWeight.w800, color: color),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (children.isEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.symmetric(vertical: 12),
              child: Text(emptyText, style: Theme.of(context).textTheme.bodySmall),
            )
          else
            ...children.take(10),
        ],
      ),
    );
  }
}

class _BackupTile extends StatelessWidget {
  const _BackupTile({
    required this.name,
    required this.meta,
    required this.accent,
    required this.busy,
    required this.onRestore,
  });

  final String name;
  final String meta;
  final Color accent;
  final bool busy;
  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    return Container(
      margin: const EdgeInsetsDirectional.only(bottom: 6),
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.tabular(
                      TextStyle(fontSize: 12, color: tokens.textMuted),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: accent,
              padding: const EdgeInsetsDirectional.symmetric(horizontal: 10),
            ),
            onPressed: busy ? null : onRestore,
            child: const Text('استعادة'),
          ),
        ],
      ),
    );
  }
}
