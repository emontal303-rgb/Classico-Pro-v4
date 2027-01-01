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
import 'package:printing/printing.dart';

/// Mobile touch-sized (`>= 48dp`) button to create a `.cbk.gz` backup and save
/// it to a user-selected directory (falls back to system share/save sheet if
/// the OS restricts direct folder writes).
class MobileSaveBackupToPathButton extends ConsumerStatefulWidget {
  const MobileSaveBackupToPathButton({required this.enabled, super.key});

  final bool enabled;

  @override
  ConsumerState<MobileSaveBackupToPathButton> createState() =>
      _MobileSaveBackupToPathButtonState();
}

class _MobileSaveBackupToPathButtonState
    extends ConsumerState<MobileSaveBackupToPathButton> {
  bool _saving = false;

  Future<void> _saveToPath() async {
    final StaffSession? session = ref.read(activeStaffSessionProvider);
    if (session == null) return;

    final DateTime now = DateTime.now();
    final String stamp =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}_'
        '${now.hour.toString().padLeft(2, '0')}-${now.minute.toString().padLeft(2, '0')}';
    final String fileName = 'classico_backup_$stamp.cbk.gz';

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
      final File sourceFile = File(sourcePath);

      bool savedDirectly = false;
      try {
        final String? dir = await getDirectoryPath(confirmButtonText: 'حفظ هنا');
        if (dir == null) {
          return;
        }
        final String dest = p.join(dir, fileName);
        await sourceFile.copy(dest);
        savedDirectly = true;
        if (mounted) {
          ref.read(toastProvider.notifier).success('تم حفظ النسخة في المسار المحدد.');
        }
      } on Object {
        // Android SAF may restrict raw directory copies; fall back to share/save sheet.
      }
      if (!savedDirectly) {
        final bytes = await sourceFile.readAsBytes();
        await Printing.sharePdf(bytes: bytes, filename: fileName);
      }
      if (mounted) {
        await ref.read(backupsListProvider.notifier).refresh();
      }
    } on Exception catch (e) {
      if (mounted) {
        ref.read(toastProvider.notifier).error('تعذر حفظ النسخة: $e');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: OutlinedButton.icon(
        onPressed: (widget.enabled && !_saving) ? _saveToPath : null,
        icon: _saving
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : AppIcons.build(AppIcons.hardDrive, size: 17),
        label: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('حفظ في مسار محدد', maxLines: 1),
        ),
      ),
    );
  }
}

/// Mobile-only touch-sized (`>= 48dp`) button to pick and import either a
/// Classico Pro `.cbk.gz` archive or a legacy Classico V3 `database.json` file.
class MobileImportBackupButton extends ConsumerWidget {
  const MobileImportBackupButton({required this.enabled, super.key});

  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: OutlinedButton.icon(
        onPressed: enabled ? () => _pickAndImport(context, ref) : null,
        icon: AppIcons.build(AppIcons.upload, size: 18),
        label: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text('استيراد نسخة من الجهاز', maxLines: 1),
        ),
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
    final bool? confirmed = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 4, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                isLegacyJson
                    ? 'استيراد نسخة Classico V3 (.json)'
                    : 'استيراد نسخة احتياطية (.cbk.gz)',
                style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'سيتم أخذ لقطة أمان قبل الاستبدال بالملف: ${picked.name}',
              ),
              const SizedBox(height: 16),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(true),
                  child: const Text('تأكيد الاستيراد'),
                ),
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: TextButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  child: const Text('إلغاء'),
                ),
              ),
            ],
          ),
        ),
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
      ref.read(toastProvider.notifier).success(res.summary!);
    }
  }
}