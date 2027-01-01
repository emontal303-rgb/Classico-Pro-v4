import 'package:classico_pro/core/backup/backups_list_controller.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/settings/system_admin_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/presentation/mobile/settings/mobile_import_backup_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

/// CountMarble-style touch-first Android panel showing BOTH Cloud and Local
/// backups with >=48dp restore and cloud-upload actions.
class MobileBackupsPanel extends ConsumerStatefulWidget {
  const MobileBackupsPanel({super.key, required this.canEdit});
  final bool canEdit;

  @override
  ConsumerState<MobileBackupsPanel> createState() => _MobileBackupsPanelState();
}

class _MobileBackupsPanelState extends ConsumerState<MobileBackupsPanel> {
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

    return Container(
      margin: const EdgeInsetsDirectional.only(top: 12),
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
              AppIcons.build(AppIcons.syncCloud, size: 20, color: tokens.info),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'النسخ السحابية والمحلية',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                tooltip: 'تحديث القوائم',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: (st.isLoading || st.isBusy)
                    ? null
                    : () => ref.read(backupsListProvider.notifier).refresh(),
                icon: AppIcons.build(AppIcons.refresh, size: 18),
              ),
            ],
          ),
          SizedBox(
            height: 48,
            child: FilledButton.icon(
              onPressed: (!widget.canEdit || st.isBusy)
                  ? null
                  : () => ref.read(backupsListProvider.notifier).uploadCloudBackupNow(),
              icon: AppIcons.build(AppIcons.cloudArrowUp, size: 18, color: tokens.onAccent),
              label: const Text('رفع نسخة سحابية الآن'),
            ),
          ),
          const SizedBox(height: 12),
          if (st.isLoading)
            const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator()))
          else ...<Widget>[
            Text(
              'النسخ السحابية (${st.cloudItems.length})',
              style: TextStyle(fontWeight: FontWeight.w800, color: tokens.info),
            ),
            const SizedBox(height: 6),
            if (st.cloudItems.isEmpty)
              Text(
                st.cloudMessage ?? 'لا توجد نسخ سحابية مرفوعة بعد.',
                style: Theme.of(context).textTheme.bodySmall,
              )
            else
              for (final e in st.cloudItems.take(8))
                _MobileBackupRow(
                  name: p.basename(e.objectKey),
                  meta: '${_fmtDate(e.createdAtUtc)} · ${_fmtSize(e.sizeBytes)}',
                  accent: tokens.info,
                  busy: st.isBusy || !widget.canEdit,
                  onRestore: () => _confirm(
                    'استعادة نسخة سحابية',
                    p.basename(e.objectKey),
                    () => ref.read(backupsListProvider.notifier).restoreCloudBackup(e),
                  ),
                ),
            const SizedBox(height: 14),
            Text(
              'النسخ المحلية (${st.localItems.length})',
              style: TextStyle(fontWeight: FontWeight.w800, color: tokens.success),
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: tokens.success,
                        foregroundColor: tokens.canvas,
                      ),
                      onPressed: (!widget.canEdit || st.isBusy)
                          ? null
                          : () async {
                              await ref
                                  .read(systemAdminProvider.notifier)
                                  .createLocalBackupNow();
                              if (mounted) {
                                await ref
                                    .read(backupsListProvider.notifier)
                                    .refresh();
                              }
                            },
                      icon: AppIcons.build(
                        AppIcons.download,
                        size: 17,
                        color: tokens.canvas,
                      ),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('حفظ نسخة محلية', maxLines: 1),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: MobileSaveBackupToPathButton(
                    enabled: widget.canEdit && !st.isBusy,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            MobileImportBackupButton(enabled: widget.canEdit && !st.isBusy),
            const SizedBox(height: 8),
            if (st.localItems.isEmpty)
              Text('لا توجد نسخ محلية محفوظة بعد.', style: Theme.of(context).textTheme.bodySmall)
            else
              for (final e in st.localItems.take(8))
                _MobileBackupRow(
                  name: p.basename(e.file.path),
                  meta: '${_fmtDate(e.manifest.createdAtUtc)} · ${_fmtSize(e.file.lengthSync())} · ${e.manifest.operationalRecordCount} سجل',
                  accent: tokens.success,
                  busy: st.isBusy || !widget.canEdit,
                  onRestore: () => _confirm(
                    'استعادة نسخة محلية',
                    p.basename(e.file.path),
                    () => ref.read(backupsListProvider.notifier).restoreLocalBackup(e.file),
                  ),
                ),
          ],
        ],
      ),
    );
  }

  Future<void> _confirm(String title, String name, Future<void> Function() run) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text(title),
        content: Text('سيتم أخذ لقطة أمان قبل استعادة «$name». متابعة؟'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('استعادة')),
        ],
      ),
    );
    if (ok == true) await run();
  }
}

class _MobileBackupRow extends StatelessWidget {
  const _MobileBackupRow({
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
        color: tokens.surfaceElevated,
        borderRadius: BorderRadius.circular(10),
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
                  child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                ),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTypography.tabular(TextStyle(fontSize: 12, color: tokens.textMuted))),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            height: 44,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(foregroundColor: accent),
              onPressed: busy ? null : onRestore,
              child: const Text('استعادة'),
            ),
          ),
        ],
      ),
    );
  }
}
