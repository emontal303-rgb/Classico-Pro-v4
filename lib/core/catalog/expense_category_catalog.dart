import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:flutter/material.dart';

/// Exact 9 operating expense categories matching `public.expenses` CHECK
/// constraint and `docs/FEATURE_AUDIT_V3.md` §4.
class ExpenseCategoryDef {
  const ExpenseCategoryDef({
    required this.key,
    required this.label,
    required this.icon,
  });

  final String key;
  final String label;
  final AppIcon icon;
}

abstract final class ExpenseCategoryCatalog {
  static const List<ExpenseCategoryDef> categories = <ExpenseCategoryDef>[
    ExpenseCategoryDef(
      key: 'goods',
      label: 'بضاعة',
      icon: AppIcons.packageBox,
    ),
    ExpenseCategoryDef(
      key: 'electricity',
      label: 'كهرباء',
      icon: AppIcons.lightning,
    ),
    ExpenseCategoryDef(
      key: 'gas',
      label: 'غاز',
      icon: AppIcons.flame,
    ),
    ExpenseCategoryDef(
      key: 'water',
      label: 'مياه',
      icon: AppIcons.drop,
    ),
    ExpenseCategoryDef(
      key: 'rent',
      label: 'إيجار',
      icon: AppIcons.house,
    ),
    ExpenseCategoryDef(
      key: 'spare_parts',
      label: 'قطع غيار',
      icon: AppIcons.nut,
    ),
    ExpenseCategoryDef(
      key: 'maintenance',
      label: 'صيانة',
      icon: AppIcons.wrench,
    ),
    ExpenseCategoryDef(
      key: 'petty',
      label: 'نثرية',
      icon: AppIcons.coins,
    ),
    ExpenseCategoryDef(
      key: 'other',
      label: 'أخرى',
      icon: AppIcons.tag,
    ),
  ];

  static ExpenseCategoryDef byKey(String key) {
    for (final ExpenseCategoryDef def in categories) {
      if (def.key == key) return def;
    }
    return categories.last;
  }

  static (Color fg, Color bg) badgeColors(AppTokens tokens, String key) {
    return switch (key) {
      'goods' => (tokens.accent, tokens.accentSoft),
      'electricity' || 'gas' => (tokens.warning, tokens.warningSoft),
      'water' => (tokens.info, tokens.infoSoft),
      'rent' => (tokens.purple, tokens.purpleSoft),
      'spare_parts' || 'maintenance' => (tokens.danger, tokens.dangerSoft),
      'petty' => (tokens.success, tokens.successSoft),
      _ => (tokens.textSecondary, tokens.surfaceHover),
    };
  }
}
