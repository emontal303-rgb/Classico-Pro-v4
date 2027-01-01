import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:flutter/material.dart';

/// Operating expense categories matching `public.expenses` CHECK constraint
/// plus `internet` (`إنترنت`), which stores safely as `storageCategory: 'other'`
/// with a `[إنترنت]` note tag so it works offline & syncs to Supabase with
/// zero CHECK-constraint migrations required.
class ExpenseCategoryDef {
  const ExpenseCategoryDef({
    required this.key,
    required this.label,
    required this.icon,
    String? storageCategory,
    this.noteTag,
  }) : storageCategory = storageCategory ?? key;

  final String key;
  final String label;
  final AppIcon icon;
  final String storageCategory;
  final String? noteTag;

  String applyNoteTag(String rawNotes) {
    final String clean = rawNotes.trim();
    if (noteTag == null) return clean;
    if (clean.startsWith(noteTag!)) return clean;
    return clean.isEmpty ? noteTag! : '$noteTag $clean';
  }
}

abstract final class ExpenseCategoryCatalog {
  static const String internetTag = '[إنترنت]';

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
      key: 'internet',
      label: 'إنترنت',
      icon: AppIcons.wifiHigh,
      storageCategory: 'other',
      noteTag: internetTag,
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

  /// Resolves the UI category definition for a persisted expense row.
  static ExpenseCategoryDef resolveForExpense(String dbCategory, String notes) {
    if (dbCategory == 'other' && notes.trimLeft().startsWith(internetTag)) {
      return byKey('internet');
    }
    return byKey(dbCategory);
  }

  /// Strips the internal `[إنترنت]` prefix when displaying the note text.
  static String displayNotes(String notes) {
    final String trimmed = notes.trim();
    if (trimmed.startsWith(internetTag)) {
      return trimmed.substring(internetTag.length).trim();
    }
    return trimmed;
  }

  static (Color fg, Color bg) badgeColors(AppTokens tokens, String key) {
    return switch (key) {
      'goods' => (tokens.accent, tokens.accentSoft),
      'electricity' || 'gas' => (tokens.warning, tokens.warningSoft),
      'water' => (tokens.info, tokens.infoSoft),
      'internet' => (tokens.accentStrong, tokens.accentSoft),
      'rent' => (tokens.purple, tokens.purpleSoft),
      'spare_parts' || 'maintenance' => (tokens.danger, tokens.dangerSoft),
      'petty' => (tokens.success, tokens.successSoft),
      _ => (tokens.textSecondary, tokens.surfaceHover),
    };
  }
}