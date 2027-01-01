import 'dart:io';

import 'package:classico_pro/core/backup/backup_engine.dart';
import 'package:classico_pro/core/backup/backup_models.dart';
import 'package:classico_pro/core/backup/backups_list_controller.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/settings/system_admin_controller.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Desktop button to create a compressed `.cbk.gz` backup and save it to a
/// user-chosen folder/file path via the native Windows save dialog.
class DesktopSaveBackupToPathButton extends ConsumerStatefulWidget {
  const DesktopSaveBackupToPathButton({required this.enabled, super.key});

  final bool enabled;

  @override
  ConsumerState<DesktopSaveBackupToPathButton> createState() =>
      _DesktopSaveBackupToPathButtonState();
}

class _DesktopSaveBackupToPathButtonState
    extends ConsumerState<DesktopSaveBackupToPathButton> {
  bool _saving = false;

  Future<void> _saveToPath() async {
    final StaffSession? session = ref.read(activeStaffSessionProvider);
    if (session == null) return;

    final DateTime now = DateTime.now();
    final String stamp =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}_'
        '${now.hour.toString().padLeft(2, '0')}-${now.minute.toString().padLeft(2, '0')}';
    final String suggested = 'classico_backup_$stamp.cbk.gz';

    final FileSaveLocation? loc = await getSaveLocation(
      suggestedName: suggested,
      confirmButtonText: 'حفظ',
      acceptedTypeGroups: const <XTypeGroup>[
        XTypeGroup(
          label: 'نسخة Classico المضغوطة',
          extensions: <String>['cbk.gz', 'gz'],
        ),
      ],
    );
    if (loc == null || !mounted) return;

    setState(() => _saving = true);
    try {
      final Directory support = await getApplicationSupportDirectory();
      final BackupEngine engine = BackupEngine(
        db: ref.read(appDatabaseProvider),
        backupRootDir: Directory(p.join(support.path, 'backups')),
      );
      final BackupResult res = await engine.createLocalBackup(
        tier: BackupTier.daily,
        reason: 'manual_save_to_path',
        tenantId: session.tenantId,
        skipIfUnchanged: false,
      );
      final String? sourcePath = res.filePath;
      if (sourcePath == null) {
        throw const FileSystemException('لم يتم إنشاء ملف النسخة الاحتياطية.');
      }
      final String targetPath = loc.path.toLowerCase().endsWith('.gz')
          ? loc.path
          : '${loc.path}.cbk.gz';
      await File(sourcePath).copy(targetPath);
      if (mounted) {
        ref.read(toastProvider.notifier).success(
          'تم حفظ النسخة في:\n$targetPath',
          title: 'حفظ نسخة احتياطية',
        );
        await ref.read(backupsListProvider.notifier).refresh();
      }
    } on Exception catch (e) {
      if (mounted) {
        ref.read(toastProvider.notifier).error(
          'تعذر حفظ النسخة في المسار المحدد: $e',
          title: 'نسخة احتياطية',
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: (widget.enabled && !_saving) ? _saveToPath : null,
      icon: _saving
          ? const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : AppIcons.build(AppIcons.hardDrive, size: 15),
      label: const FittedBox(
        fit: BoxFit.scaleDown,
        child: Text('حفظ في مسار محدد', maxLines: 1),
      ),
    );
  }
}

/// Desktop-only button to pick and import either a Classico Pro `.cbk.gz`
/// archive or a legacy Classico V3 `database.json` file from local disk.
class DesktopImportBackupButton extends ConsumerWidget {
  const DesktopImportBackupButton({required this.enabled, super.key});

  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return OutlinedButton.icon(
      onPressed: enabled ? () => _pickAndImport(context, ref) : null,
      icon: AppIcons.build(AppIcons.upload, size: 15),
      label: const FittedBox(
        fit: BoxFit.scaleDown,
        child: Text('استيراد نسخة من الجهاز', maxLines: 1),
      ),
    );
  }

  Future<void> _pickAndImport(BuildContext context, WidgetRef ref) async {
    const XTypeGroup group = XTypeGroup(
      label: 'نسخ Classico الاحتياطية',
      extensions: <String>['cbk.gz', 'gz', 'json'],
    );
    final XFile? picked = await openFile(
      acceptedTypeGroups: <XTypeGroup>[group],
    );
    if (picked == null || !context.mounted) return;

    final bool isLegacyJson = picked.name.toLowerCase().endsWith('.json');
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text(
          isLegacyJson
              ? 'استيراد نسخة Classico V3 (.json)'
              : 'استيراد نسخة احتياطية (.cbk.gz)',
        ),
        content: Text(
          'سيتم أخذ لقطة أمان تلقائياً قبل استبدال البيانات المحلية بملف:\n${picked.name}'
          '${isLegacyJson ? '\n\nسيتم تحويل الأرقام لقروش صحيحة، إزالة الدفعات والمصروفات المكررة، وتشفير كلمات المرور بـ PBKDF2 قبل التطبيق.' : ''}',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('استيراد الآن'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final ({String? summary, String? error}) res = await ref
        .read(systemAdminProvider.notifier)
        .importLocalBackupFile(File(picked.path));
    if (!context.mounted) return;
    if (res.error != null) {
      ref.read(toastProvider.notifier).error(res.error!);
      return;
    }
    if (res.summary != null) {
      await showDialog<void>(
        context: context,
        builder: (BuildContext ctx) => AlertDialog(
          title: const Text('نتيجة الاستيراد والمطابقة'),
          content: Text(res.summary!),
          actions: <Widget>[
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('موافق'),
            ),
          ],
        ),
      );
    }
  }
}