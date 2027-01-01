/// Complete Classico Pro v4 RBAC permission catalog matching
/// `docs/FEATURE_AUDIT_V3.md` §8 (including `archive_tournaments`, which was
/// missing from legacy `Classico V3`).
enum AccessLevel {
  hidden,
  view,
  full;

  static AccessLevel fromString(String? raw) {
    return switch (raw?.toLowerCase().trim()) {
      'full' || 'edit' || 'write' => AccessLevel.full,
      'view' || 'read' => AccessLevel.view,
      _ => AccessLevel.hidden,
    };
  }
}

class RbacModuleDef {
  const RbacModuleDef({
    required this.key,
    required this.label,
    this.parentKey,
  });

  final String key;
  final String label;
  final String? parentKey;
}

abstract final class RbacCatalog {
  static const List<RbacModuleDef> modules = <RbacModuleDef>[
    // Main operational pages (including Home Dashboard)
    RbacModuleDef(key: 'home', label: 'الرئيسية (لوحة التحكم)'),
    RbacModuleDef(key: 'monitoring', label: 'الأجهزة والغرف'),
    RbacModuleDef(key: 'lounge', label: 'الصالة والكاشير'),
    RbacModuleDef(key: 'customers', label: 'حسابات العملاء'),
    RbacModuleDef(key: 'expenses', label: 'المصروفات'),
    RbacModuleDef(key: 'menu', label: 'قائمة الأسعار والمخزون'),
    RbacModuleDef(key: 'gamepad', label: 'فحص الأذرع'),
    // Archive + all 7 child tabs (including `archive_tournaments`!)
    RbacModuleDef(key: 'archive', label: 'الأرشيف'),
    RbacModuleDef(
      key: 'archive_devices',
      label: 'أرشيف الأجهزة',
      parentKey: 'archive',
    ),
    RbacModuleDef(
      key: 'archive_lounge',
      label: 'أرشيف الصالة',
      parentKey: 'archive',
    ),
    RbacModuleDef(
      key: 'archive_customers',
      label: 'أرشيف العملاء',
      parentKey: 'archive',
    ),
    RbacModuleDef(
      key: 'archive_expenses',
      label: 'أرشيف المصروفات',
      parentKey: 'archive',
    ),
    RbacModuleDef(
      key: 'archive_salaries',
      label: 'أرشيف المرتبات',
      parentKey: 'archive',
    ),
    RbacModuleDef(
      key: 'archive_tournaments',
      label: 'أرشيف البطولات',
      parentKey: 'archive',
    ),
    RbacModuleDef(
      key: 'archive_global',
      label: 'الأرشيف الشامل',
      parentKey: 'archive',
    ),
    // Settings + all 9 child tabs
    RbacModuleDef(key: 'settings', label: 'لوحة الإدارة'),
    RbacModuleDef(
      key: 'settings_staff',
      label: 'إدارة الموظفين',
      parentKey: 'settings',
    ),
    RbacModuleDef(
      key: 'settings_salaries',
      label: 'المرتبات والمسحوبات',
      parentKey: 'settings',
    ),
    RbacModuleDef(
      key: 'settings_journal',
      label: 'اليومية وتقفيل الوردية',
      parentKey: 'settings',
    ),
    RbacModuleDef(
      key: 'settings_reports',
      label: 'التقارير والأرباح',
      parentKey: 'settings',
    ),
    RbacModuleDef(
      key: 'settings_analytics',
      label: 'ذكاء الأعمال (BI)',
      parentKey: 'settings',
    ),
    RbacModuleDef(
      key: 'settings_activity',
      label: 'سجل النشاط',
      parentKey: 'settings',
    ),
    RbacModuleDef(
      key: 'settings_identity',
      label: 'الهوية وتسعير الأجهزة',
      parentKey: 'settings',
    ),
    RbacModuleDef(
      key: 'settings_system',
      label: 'النظام والنسخ الاحتياطي',
      parentKey: 'settings',
    ),
    RbacModuleDef(
      key: 'settings_subscription',
      label: 'الاشتراك وتعدد الأجهزة',
      parentKey: 'settings',
    ),
  ];

  /// 8 pages controllable via Settings -> System visibility toggles.
  static const Set<String> toggleableVisibilityKeys = <String>{
    'home',
    'monitoring',
    'lounge',
    'customers',
    'expenses',
    'archive',
    'menu',
    'gamepad',
  };

  static final List<String> allKeys =
      modules.map((RbacModuleDef m) => m.key).toList(growable: false);

  static List<String> childrenOf(String parentKey) => modules
      .where((RbacModuleDef m) => m.parentKey == parentKey)
      .map((RbacModuleDef m) => m.key)
      .toList(growable: false);

  static String? parentOf(String key) {
    for (final RbacModuleDef def in modules) {
      if (def.key == key) return def.parentKey;
    }
    return null;
  }

  /// Applies cascading parent ↔ child rules:
  /// - Setting a parent to `hidden` hides all children.
  /// - Elevating a child above `hidden` ensures its parent is at least `view`.
  static Map<String, AccessLevel> applyCascade(
    Map<String, AccessLevel> current,
    String key,
    AccessLevel nextLevel,
  ) {
    final Map<String, AccessLevel> updated = Map<String, AccessLevel>.from(
      current,
    )..[key] = nextLevel;

    final List<String> children = childrenOf(key);
    if (children.isNotEmpty) {
      for (final String child in children) {
        if (nextLevel == AccessLevel.hidden) {
          updated[child] = AccessLevel.hidden;
        } else if (nextLevel == AccessLevel.view &&
            (updated[child] ?? AccessLevel.hidden) == AccessLevel.full) {
          updated[child] = AccessLevel.view;
        }
      }
    }

    final String? parent = parentOf(key);
    if (parent != null && nextLevel != AccessLevel.hidden) {
      final AccessLevel parentLevel = updated[parent] ?? AccessLevel.hidden;
      if (parentLevel == AccessLevel.hidden) {
        updated[parent] = AccessLevel.view;
      }
    }
    return updated;
  }

  /// Serializes RBAC map in the V2 format understood by Postgres
  /// `app_security.auth_has_permission(...)`.
  static Map<String, dynamic> toPermissionsPayload(
    Map<String, AccessLevel> levels,
  ) {
    return <String, dynamic>{
      'schema_version': 2,
      'modules': <String, dynamic>{
        for (final String key in allKeys)
          key: <String, dynamic>{
            'level': (levels[key] ?? AccessLevel.hidden).name,
            'view': (levels[key] ?? AccessLevel.hidden) != AccessLevel.hidden,
            'edit': (levels[key] ?? AccessLevel.hidden) == AccessLevel.full,
          },
      },
    };
  }

  static Map<String, AccessLevel> allFull() => <String, AccessLevel>{
    for (final String key in allKeys) key: AccessLevel.full,
  };

  static Map<String, AccessLevel> allHidden() => <String, AccessLevel>{
    for (final String key in allKeys) key: AccessLevel.hidden,
  };

  static Map<String, AccessLevel> cashierPreset() {
    final Map<String, AccessLevel> map = allHidden();
    map['home'] = AccessLevel.view;
    map['monitoring'] = AccessLevel.full;
    map['lounge'] = AccessLevel.full;
    map['customers'] = AccessLevel.full;
    map['expenses'] = AccessLevel.view;
    map['menu'] = AccessLevel.view;
    map['gamepad'] = AccessLevel.full;
    return map;
  }

  static Map<String, AccessLevel> parseLevels(Map<String, dynamic> json) {
    final Map<String, AccessLevel> result = allHidden();
    final Object? rawModules = json['modules'];
    if (rawModules is! Map) return result;
    for (final String key in allKeys) {
      final Object? entry = rawModules[key];
      if (entry is String) {
        result[key] = AccessLevel.fromString(entry);
      } else if (entry is Map) {
        if (entry['level'] is String) {
          result[key] = AccessLevel.fromString(entry['level'] as String);
        } else if (entry['edit'] == true) {
          result[key] = AccessLevel.full;
        } else if (entry['view'] == true) {
          result[key] = AccessLevel.view;
        }
      }
    }
    return result;
  }
}
