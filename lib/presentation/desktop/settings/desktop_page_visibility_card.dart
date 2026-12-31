import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/settings/system_admin_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Attractive icon-badged live-synced Page Visibility Control Center for
/// Desktop Settings -> System. Flipping any toggle immediately hides/shows
/// the destination in `DesktopTopBar` and persists to `tenants.page_visibility_json`.
class DesktopPageVisibilityCard extends ConsumerWidget {
  const DesktopPageVisibilityCard({
    super.key,
    required this.hiddenPages,
    required this.canWrite,
  });

  final Set<String> hiddenPages;
  final bool canWrite;

  static const List<({String key, String label, AppIcon icon})> _items =
      <({String key, String label, AppIcon icon})>[
        (key: 'monitoring', label: 'الأجهزة والغرف', icon: AppIcons.monitoringActive),
        (key: 'lounge', label: 'الصالة والكاشير', icon: AppIcons.loungeActive),
        (key: 'customers', label: 'حسابات العملاء', icon: AppIcons.customersActive),
        (key: 'expenses', label: 'المصروفات', icon: AppIcons.expensesActive),
        (key: 'archive', label: 'الأرشيف', icon: AppIcons.archiveActive),
        (key: 'menu', label: 'قائمة الأسعار', icon: AppIcons.menuActive),
        (key: 'gamepad', label: 'فحص الأذرع', icon: AppIcons.gamepadActive),
      ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = AppTokens.of(context);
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
          Row(
            children: <Widget>[
              AppIcons.build(AppIcons.eye, size: 19, color: accentFg),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'مركز التحكم في ظهور الصفحات (للمدير فقط)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: tokens.successSoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'مزامنة فورية مع الهيدر',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: tokens.success,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: _items.map((item) {
              final bool visible = !hiddenPages.contains(item.key);
              void toggle(bool v) => ref
                  .read(systemAdminProvider.notifier)
                  .togglePageVisibility(item.key, v);
              return MergeSemantics(
                child: Semantics(
                  label: '${item.label}، ${visible ? 'ظاهرة' : 'مخفية'}',
                  toggled: visible,
                  child: Material(
                    color: visible ? tokens.surfaceElevated : tokens.canvas,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      onTap: canWrite ? () => toggle(!visible) : null,
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        width: 224,
                        padding: const EdgeInsetsDirectional.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: visible
                                ? accentFg.withValues(alpha: 0.45)
                                : tokens.borderSubtle,
                          ),
                        ),
                        child: Row(
                          children: <Widget>[
                            ExcludeSemantics(
                              child: Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: visible
                                      ? tokens.accentSoft
                                      : tokens.surfaceHeader,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Center(
                                  child: AppIcons.build(
                                    item.icon,
                                    size: 20,
                                    color: visible ? accentFg : tokens.textMuted,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    item.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.labelLarge
                                        ?.copyWith(
                                          color: visible
                                              ? tokens.textPrimary
                                              : tokens.textMuted,
                                        ),
                                  ),
                                  Text(
                                    visible ? 'ظاهرة' : 'مخفية',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: visible
                                          ? tokens.success
                                          : tokens.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Switch(
                              value: visible,
                              onChanged: canWrite ? toggle : null,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(growable: false),
          ),
        ],
      ),
    );
  }
}
