import 'dart:io';

import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/settings/system_admin_controller.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
        label: const Text('استيراد نسخة محلية (.cbk.gz / V3 .json)'),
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
