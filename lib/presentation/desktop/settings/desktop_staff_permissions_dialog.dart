import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/rbac_catalog.dart';
import 'package:classico_pro/core/settings/staff_admin_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Polished, color-coded RBAC Permissions modal for Desktop Staff Management:
/// - Shield icon header + live counts (`تحكم` / `رؤية` / `مخفي`)
/// - Quick bulk actions (`الكل تحكم` · `الكل رؤية` · `الكل مخفي`)
/// - Phosphor icons per parent module & indented child tree
/// - Distinct semantic colors per access level (`danger`/`info`/`success`)
/// Reusable full-height professional Desktop RBAC permissions window.
Future<Map<String, AccessLevel>?> showDesktopPermissionsPickerDialog(
  BuildContext context, {
  required String title,
  required Map<String, AccessLevel> initial,
}) async {
  Map<String, AccessLevel> working = Map<String, AccessLevel>.from(initial);
  final bool? saved = await showDialog<bool>(
    context: context,
    builder: (BuildContext ctx) => StatefulBuilder(
      builder: (BuildContext ctx, StateSetter setLocal) {
        final AppTokens t = AppTokens.of(ctx);
        final Color accentFg = t.isDark ? t.accent : t.accentStrong;
        int fullCnt = 0;
        int viewCnt = 0;
        int hiddenCnt = 0;
        for (final RbacModuleDef m in RbacCatalog.modules) {
          switch (working[m.key] ?? AccessLevel.hidden) {
            case AccessLevel.full:
              fullCnt++;
            case AccessLevel.view:
              viewCnt++;
            case AccessLevel.hidden:
              hiddenCnt++;
          }
        }
        void setAll(AccessLevel lvl) {
          setLocal(() {
            working = <String, AccessLevel>{
              for (final RbacModuleDef m in RbacCatalog.modules) m.key: lvl,
            };
          });
        }

        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680, maxHeight: 680),
            child: Container(
              padding: const EdgeInsetsDirectional.all(22),
              decoration: BoxDecoration(
                color: t.surfaceElevated,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: t.borderStrong),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: t.shadowSoft,
                    blurRadius: 28,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: t.accentSoft,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Center(
                          child: AppIcons.build(
                            AppIcons.key,
                            size: 23,
                            color: accentFg,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Wrap(
                              spacing: 8,
                              children: <Widget>[
                                _CountChip('تحكم: $fullCnt', t.success),
                                _CountChip('رؤية: $viewCnt', t.info),
                                _CountChip('مخفي: $hiddenCnt', t.textMuted),
                              ],
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'إغلاق',
                        onPressed: () => Navigator.of(ctx).pop(false),
                        icon: const Icon(AppIcons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: <Widget>[
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 34),
                          foregroundColor: t.success,
                          side: BorderSide(color: t.success.withValues(alpha: 0.45)),
                        ),
                        onPressed: () => setAll(AccessLevel.full),
                        icon: AppIcons.build(AppIcons.check, size: 15, color: t.success),
                        label: const Text('الكل تحكم'),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 34),
                          foregroundColor: t.info,
                          side: BorderSide(color: t.info.withValues(alpha: 0.45)),
                        ),
                        onPressed: () => setAll(AccessLevel.view),
                        icon: AppIcons.build(AppIcons.eye, size: 15, color: t.info),
                        label: const Text('الكل رؤية'),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 34),
                          foregroundColor: t.textSecondary,
                        ),
                        onPressed: () => setAll(AccessLevel.hidden),
                        icon: AppIcons.build(AppIcons.close, size: 15, color: t.textSecondary),
                        label: const Text('الكل مخفي'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Divider(color: t.borderSubtle, height: 1),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView.builder(
                      itemCount: RbacCatalog.modules.length,
                      itemBuilder: (BuildContext _, int i) {
                        final RbacModuleDef m = RbacCatalog.modules[i];
                        final bool isChild = m.parentKey != null;
                        final AccessLevel current =
                            working[m.key] ?? AccessLevel.hidden;
                        return Container(
                          margin: EdgeInsetsDirectional.only(
                            start: isChild ? 26 : 0,
                            bottom: 6,
                          ),
                          padding: const EdgeInsetsDirectional.symmetric(
                            horizontal: 10,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: isChild
                                ? t.canvas.withValues(alpha: 0.5)
                                : t.surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isChild ? t.borderSubtle : t.borderStrong.withValues(alpha: 0.5),
                            ),
                          ),
                          child: Row(
                            children: <Widget>[
                              if (!isChild) ...<Widget>[
                                Container(
                                  width: 30,
                                  height: 30,
                                  decoration: BoxDecoration(
                                    color: t.accentSoft,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Center(
                                    child: AppIcons.build(
                                      _iconForModule(m.key),
                                      size: 16,
                                      color: accentFg,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                              ] else
                                Padding(
                                  padding: const EdgeInsetsDirectional.only(end: 6),
                                  child: Text(
                                    '↳',
                                    style: TextStyle(color: t.textMuted, fontWeight: FontWeight.w700),
                                  ),
                                ),
                              Expanded(
                                child: Text(
                                  m.label,
                                  style: TextStyle(
                                    fontSize: isChild ? 12.5 : 13.5,
                                    fontWeight: isChild ? FontWeight.w600 : FontWeight.w800,
                                    color: current == AccessLevel.hidden
                                        ? t.textMuted
                                        : t.textPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              _LevelPills(
                                selected: current,
                                tokens: t,
                                onSelect: (AccessLevel next) {
                                  setLocal(() {
                                    working = RbacCatalog.applyCascade(
                                      working,
                                      m.key,
                                      next,
                                    );
                                  });
                                },
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                          onPressed: () => Navigator.of(ctx).pop(false),
                          child: const Text('إلغاء'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                          onPressed: () => Navigator.of(ctx).pop(true),
                          icon: AppIcons.build(AppIcons.check, size: 18, color: t.onAccent),
                          label: const Text('حفظ الصلاحيات'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
  return saved == true ? working : null;
}

Future<void> showDesktopStaffPermissionsDialog(
  BuildContext context,
  WidgetRef ref,
  StaffAdminVm emp,
) async {
  final Map<String, AccessLevel>? updated =
      await showDesktopPermissionsPickerDialog(
        context,
        title: 'صلاحيات الموظف — ${emp.label}',
        initial: emp.permissions,
      );
  if (updated == null) return;
  final String? err = await ref
      .read(staffAdminProvider.notifier)
      .updatePermissions(userId: emp.id, permissions: updated);
  if (err != null) {
    ref.read(toastProvider.notifier).error(err);
  } else {
    ref.read(toastProvider.notifier).success('تم تحديث الصلاحيات وتطبيقها فوراً.');
  }
}

AppIcon _iconForModule(String key) => switch (key) {
  'monitoring' => AppIcons.monitoringActive,
  'lounge' => AppIcons.loungeActive,
  'customers' => AppIcons.customersActive,
  'expenses' => AppIcons.expensesActive,
  'menu' => AppIcons.menuActive,
  'gamepad' => AppIcons.gamepadActive,
  'archive' => AppIcons.archiveActive,
  'settings' => AppIcons.settingsActive,
  _ => AppIcons.key,
};

class _CountChip extends StatelessWidget {
  const _CountChip(this.label, this.color);
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: color),
    );
  }
}

class _LevelPills extends StatelessWidget {
  const _LevelPills({
    required this.selected,
    required this.tokens,
    required this.onSelect,
  });

  final AccessLevel selected;
  final AppTokens tokens;
  final ValueChanged<AccessLevel> onSelect;

  @override
  Widget build(BuildContext context) {
    Widget pill(AccessLevel level, String label, Color color) {
      final bool active = selected == level;
      return InkWell(
        onTap: () => onSelect(level),
        borderRadius: BorderRadius.circular(8),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: active ? color.withValues(alpha: 0.2) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: active ? color : Colors.transparent,
              width: 1.2,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: active ? FontWeight.w800 : FontWeight.w600,
              color: active ? color : tokens.textMuted,
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: tokens.surfaceHeader,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          pill(AccessLevel.hidden, 'مخفي', tokens.danger),
          pill(AccessLevel.view, 'رؤية', tokens.info),
          pill(AccessLevel.full, 'تحكم', tokens.success),
        ],
      ),
    );
  }
}
