import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/maintenance/cache_cleaner_models.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/settings/branch_scope_controller.dart';
import 'package:classico_pro/core/settings/system_admin_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/desktop/settings/desktop_import_backup_button.dart';
import 'package:classico_pro/presentation/desktop/updates/desktop_update_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class DesktopSystemTab extends ConsumerStatefulWidget {
  const DesktopSystemTab({super.key});

  @override
  ConsumerState<DesktopSystemTab> createState() => _DesktopSystemTabState();
}

class _DesktopSystemTabState extends ConsumerState<DesktopSystemTab> {
  static const List<({String key, String label})> _visibilityItems =
      <({String key, String label})>[
        (key: 'monitoring', label: 'الأجهزة والغرف'),
        (key: 'lounge', label: 'الصالة والكاشير'),
        (key: 'customers', label: 'حسابات العملاء'),
        (key: 'expenses', label: 'المصروفات'),
        (key: 'archive', label: 'الأرشيف'),
        (key: 'menu', label: 'قائمة الأسعار'),
        (key: 'gamepad', label: 'فحص الأذرع'),
      ];

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(
      () => ref.read(systemAdminProvider.notifier).refresh(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final SystemAdminState state = ref.watch(systemAdminProvider);
    final bool isAdmin = ref.watch(activeStaffSessionProvider)?.isAdmin ?? false;
    final bool readOnly = ref.watch(branchScopeProvider).isReadOnlyView;
    final bool canWrite = isAdmin && !readOnly;
    final CacheCleanupPreview? preview = state.cachePreview;

    return ListView(
      children: <Widget>[
        if (state.statusMessage != null)
          _Banner(state.statusMessage!, tokens.success, tokens.successSoft),
        if (state.errorMessage != null)
          _Banner(state.errorMessage!, tokens.danger, tokens.dangerSoft),
        // 1. Page Visibility Center (7 toggles)
        _SectionCard(
          title: 'مركز التحكم في ظهور الصفحات (للمدير فقط)',
          icon: AppIcons.eye,
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            children: _visibilityItems.map((item) {
              final bool visible = !state.hiddenPages.contains(item.key);
              return Container(
                width: 210,
                padding: const EdgeInsetsDirectional.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: tokens.surfaceElevated,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: tokens.borderSubtle),
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(child: Text(item.label, style: const TextStyle(fontSize: 12))),
                    Switch(
                      value: visible,
                      onChanged: canWrite
                          ? (bool v) => ref
                                .read(systemAdminProvider.notifier)
                                .togglePageVisibility(item.key, v)
                          : null,
                    ),
                  ],
                ),
              );
            }).toList(growable: false),
          ),
        ),
        const SizedBox(height: 12),
        // 2. Smart Cache Cleaner
        _SectionCard(
          title: 'صيانة النظام وتنظيف الكاش الذكي',
          icon: AppIcons.broom,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (preview != null)
                Text(
                  'جاهز للتنظيف: ${(preview.totalBytesToFree / 1024).toStringAsFixed(1)} KB ملفات مؤقتة وكاش + ${preview.syncedOutboxRowsToPurge} سجل مزامنة مكتمل. (لا يمس أي فواتير أو عملاء!)',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: state.isBusy
                    ? null
                    : () => ref.read(systemAdminProvider.notifier).runSmartCacheClean(),
                icon: AppIcons.build(AppIcons.broom, size: 16, color: tokens.onAccent),
                label: const Text('تنظيف الكاش وتحسين قاعدة البيانات'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // 3. Smart Archive Cutoff (3 / 6 / 12 months)
        _SectionCard(
          title: 'الأرشفة الذكية (تخفيف العرض السريع)',
          icon: AppIcons.archiveBox,
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              for (final int m in const <int>[3, 6, 12])
                ChoiceChip(
                  label: Text('أقدم من $m أشهر'),
                  selected: state.archiveMonthsCutoff == m,
                  onSelected: (_) => ref
                      .read(systemAdminProvider.notifier)
                      .setArchiveCutoffMonths(m),
                ),
              Text(
                'عدد الجلسات المغلقة الأقدم من ${state.archiveMonthsCutoff} أشهر: ${state.archivableSessionsCount}',
                style: AppTypography.tabular(Theme.of(context).textTheme.bodySmall ?? const TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // 4. Backup & Recovery (.cbk.gz GFS)
        _SectionCard(
          title: 'النسخ الاحتياطي المضغوط (.cbk.gz) والاستعادة',
          icon: AppIcons.hardDrive,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  FilledButton.icon(
                    onPressed: state.isBusy || readOnly
                        ? null
                        : () => ref
                              .read(systemAdminProvider.notifier)
                              .createLocalBackupNow(),
                    icon: AppIcons.build(AppIcons.download, size: 16, color: tokens.onAccent),
                    label: const Text('حفظ نسخة احتياطية الآن (.cbk.gz)'),
                  ),
                  DesktopImportBackupButton(enabled: canWrite && !state.isBusy),
                ],
              ),
              const SizedBox(height: 10),
              if (state.backupCandidates.isEmpty)
                Text(
                  'لا توجد نسخ محلية بعد.',
                  style: Theme.of(context).textTheme.bodySmall,
                )
              else
                for (final c in state.backupCandidates.take(6))
                  Container(
                    margin: const EdgeInsetsDirectional.only(bottom: 6),
                    padding: const EdgeInsetsDirectional.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: tokens.surfaceElevated,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: tokens.borderSubtle),
                    ),
                    child: Row(
                      children: <Widget>[
                        AppIcons.build(AppIcons.database, size: 16, color: tokens.info),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${c.manifest.tier.name} · ${c.manifest.createdAtUtc.toLocal().toString().substring(0, 16)} · ${c.manifest.operationalRecordCount} سجل',
                            style: AppTypography.tabular(const TextStyle(fontSize: 12)),
                          ),
                        ),
                        OutlinedButton(
                          onPressed: canWrite && !state.isBusy
                              ? () => _confirmRestore(c)
                              : null,
                          child: const Text('استعادة'),
                        ),
                      ],
                    ),
                  ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const DesktopUpdateCard(),
        const SizedBox(height: 12),
        // 5. Danger Zone — 3-step Factory Reset (`RESET`)
        Container(
          padding: const EdgeInsetsDirectional.all(14),
          decoration: BoxDecoration(
            color: tokens.dangerSoft,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: tokens.danger),
          ),
          child: Row(
            children: <Widget>[
              AppIcons.build(AppIcons.shieldWarning, size: 22, color: tokens.danger),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'منطقة الخطر — إعادة ضبط المصنع',
                      style: TextStyle(fontWeight: FontWeight.w800, color: tokens.danger),
                    ),
                    Text(
                      'يُؤخذ Snapshot أمان تلقائياً قبل المسح، ويتطلب 3 خطوات تأكيد وكتابة RESET.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: tokens.danger,
                  foregroundColor: Theme.of(context).colorScheme.onError,
                ),
                onPressed: canWrite && !state.isBusy ? _startThreeStepReset : null,
                child: const Text('إعادة ضبط المصنع'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _confirmRestore(SystemBackupCandidateVm candidate) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('تأكيد استعادة النسخة'),
        content: Text(
          'سيتم أخذ لقطة تراجع تلقائياً ثم استعادة ${candidate.manifest.operationalRecordCount} سجل تشغيلي.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('استعادة الآن'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final String? err = await ref
        .read(systemAdminProvider.notifier)
        .restoreFromFile(candidate.file);
    if (!mounted) return;
    if (err != null) ref.read(toastProvider.notifier).error(err);
  }

  Future<void> _startThreeStepReset() async {
    // Step 1 warning
    final bool? s1 = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('تحذير (1/3): إعادة ضبط المصنع'),
        content: const Text('هل أنت متأكد من رغبتك في مسح كل البيانات المحلية والبدء من جديد؟'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('متابعة')),
        ],
      ),
    );
    if (s1 != true || !mounted) return;

    // Step 2 final warning
    final bool? s2 = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('تأكيد نهائي (2/3)'),
        content: const Text('سيتم حفظ نسخة أمان (.cbk.gz) ثم تصفير قاعدة البيانات بالكامل.'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('تراجع')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('أفهم المخاطر')),
        ],
      ),
    );
    if (s2 != true || !mounted) return;

    // Step 3 type RESET
    final TextEditingController confirmCtrl = TextEditingController();
    final bool? s3 = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('التأكيد بالكتابة (3/3)'),
        content: TextField(
          controller: confirmCtrl,
          decoration: const InputDecoration(
            labelText: 'اكتب كلمة RESET بالإنجليزية',
            isDense: true,
          ),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('تنفيذ إعادة الضبط')),
        ],
      ),
    );
    final String word = confirmCtrl.text;
    confirmCtrl.dispose();
    if (s3 != true || !mounted) return;
    final String? err = await ref
        .read(systemAdminProvider.notifier)
        .performFactoryReset(word);
    if (mounted && err != null) {
      ref.read(toastProvider.notifier).error(err);
    }
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.icon,
    required this.child,
  });

  final String title;
  final AppIcon icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    return Container(
      padding: const EdgeInsetsDirectional.all(14),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              AppIcons.build(icon, size: 18, color: tokens.accent),
              const SizedBox(width: 8),
              Text(title, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner(this.text, this.color, this.bg);

  final String text;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsetsDirectional.only(bottom: 10),
    padding: const EdgeInsetsDirectional.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
    child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12)),
  );
}
