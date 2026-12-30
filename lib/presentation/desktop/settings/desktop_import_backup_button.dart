import 'dart:io';

import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/settings/system_admin_controller.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Desktop-only button to pick and import either a Classico Pro `.cbk.gz`
/// archive or a legacy Classico V3 `database.json` file from local disk.
class DesktopImportBackupButton extends ConsumerWidget {
  const DesktopImportBackupButton({required this.enabled, super.key});

  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return OutlinedButton.icon(
      onPressed: enabled ? () => _pickAndImport(context, ref) : null,
      icon: AppIcons.build(AppIcons.upload, size: 16),
      label: const Text('استيراد نسخة من الجهاز (.cbk.gz / V3 .json)'),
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
