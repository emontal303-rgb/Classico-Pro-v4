import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/rbac_catalog.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:flutter/material.dart';

/// Full-screen professional Android RBAC permissions editor (`>= 48dp` touch
/// targets, live counters, bulk actions, icons per module & semantic colors).
Future<Map<String, AccessLevel>?> openMobilePermissionsScreen(
  BuildContext context, {
  required String title,
  required Map<String, AccessLevel> initial,
}) {
  return Navigator.of(context).push<Map<String, AccessLevel>>(
    MaterialPageRoute<Map<String, AccessLevel>>(
      fullscreenDialog: true,
      builder: (BuildContext _) =>
          _MobilePermissionsScreen(title: title, initial: initial),
    ),
  );
}

class _MobilePermissionsScreen extends StatefulWidget {
  const _MobilePermissionsScreen({
    required this.title,
    required this.initial,
  });

  final String title;
  final Map<String, AccessLevel> initial;

  @override
  State<_MobilePermissionsScreen> createState() =>
      _MobilePermissionsScreenState();
}

class _MobilePermissionsScreenState extends State<_MobilePermissionsScreen> {
  late Map<String, AccessLevel> _working;

  @override
  void initState() {
    super.initState();
    _working = Map<String, AccessLevel>.from(widget.initial);
  }

  void _setAll(AccessLevel lvl) {
    setState(() {
      _working = <String, AccessLevel>{
        for (final RbacModuleDef m in RbacCatalog.modules) m.key: lvl,
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens t = AppTokens.of(context);
    final Color accentFg = t.isDark ? t.accent : t.accentStrong;
    int fullCnt = 0;
    int viewCnt = 0;
    int hiddenCnt = 0;
    for (final RbacModuleDef m in RbacCatalog.modules) {
      switch (_working[m.key] ?? AccessLevel.hidden) {
        case AccessLevel.full:
          fullCnt++;
        case AccessLevel.view:
          viewCnt++;
        case AccessLevel.hidden:
          hiddenCnt++;
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: FilledButton.icon(
              onPressed: () => Navigator.of(context).pop(_working),
              icon: AppIcons.build(AppIcons.check, size: 17, color: t.onAccent),
              label: const Text('حفظ'),
            ),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Container(
            padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 14, 10),
            color: t.surface,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Wrap(
                  spacing: 12,
                  children: <Widget>[
                    Text('تحكم: $fullCnt', style: TextStyle(color: t.success, fontWeight: FontWeight.w800)),
                    Text('رؤية: $viewCnt', style: TextStyle(color: t.info, fontWeight: FontWeight.w800)),
                    Text('مخفي: $hiddenCnt', style: TextStyle(color: t.textMuted, fontWeight: FontWeight.w800)),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: <Widget>[
                    OutlinedButton(
                      onPressed: () => _setAll(AccessLevel.full),
                      child: Text('الكل تحكم', style: TextStyle(color: t.success)),
                    ),
                    OutlinedButton(
                      onPressed: () => _setAll(AccessLevel.view),
                      child: Text('الكل رؤية', style: TextStyle(color: t.info)),
                    ),
                    OutlinedButton(
                      onPressed: () => _setAll(AccessLevel.hidden),
                      child: Text('الكل مخفي', style: TextStyle(color: t.textSecondary)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Divider(color: t.borderSubtle, height: 1),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsetsDirectional.all(14),
              itemCount: RbacCatalog.modules.length,
              itemBuilder: (BuildContext _, int i) {
                final RbacModuleDef m = RbacCatalog.modules[i];
                final bool isChild = m.parentKey != null;
                final AccessLevel current = _working[m.key] ?? AccessLevel.hidden;
                return Container(
                  margin: EdgeInsetsDirectional.only(
                    start: isChild ? 20 : 0,
                    bottom: 8,
                  ),
                  padding: const EdgeInsetsDirectional.all(12),
                  decoration: BoxDecoration(
                    color: isChild ? t.surface : t.surfaceElevated,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isChild ? t.borderSubtle : t.borderStrong.withValues(alpha: 0.55),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          if (!isChild) ...<Widget>[
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: t.accentSoft,
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Center(
                                child: AppIcons.build(
                                  _mobileModuleIcon(m.key),
                                  size: 17,
                                  color: accentFg,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                          ],
                          Expanded(
                            child: Text(
                              isChild ? '↳ ${m.label}' : m.label,
                              style: TextStyle(
                                fontSize: isChild ? 13 : 14,
                                fontWeight: isChild ? FontWeight.w600 : FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: <Widget>[
                          _MobileLevelBtn(
                            label: 'مخفي',
                            selected: current == AccessLevel.hidden,
                            color: t.danger,
                            onTap: () => setState(() {
                              _working = RbacCatalog.applyCascade(_working, m.key, AccessLevel.hidden);
                            }),
                          ),
                          const SizedBox(width: 6),
                          _MobileLevelBtn(
                            label: 'رؤية',
                            selected: current == AccessLevel.view,
                            color: t.info,
                            onTap: () => setState(() {
                              _working = RbacCatalog.applyCascade(_working, m.key, AccessLevel.view);
                            }),
                          ),
                          const SizedBox(width: 6),
                          _MobileLevelBtn(
                            label: 'تحكم',
                            selected: current == AccessLevel.full,
                            color: t.success,
                            onTap: () => setState(() {
                              _working = RbacCatalog.applyCascade(_working, m.key, AccessLevel.full);
                            }),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _MobileLevelBtn extends StatelessWidget {
  const _MobileLevelBtn({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppTokens t = AppTokens.of(context);
    return Expanded(
      child: SizedBox(
        height: 44,
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            backgroundColor: selected ? color.withValues(alpha: 0.18) : Colors.transparent,
            side: BorderSide(color: selected ? color : t.borderSubtle, width: selected ? 1.4 : 1),
            foregroundColor: selected ? color : t.textMuted,
          ),
          onPressed: onTap,
          child: Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
      ),
    );
  }
}

AppIcon _mobileModuleIcon(String key) => switch (key) {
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
