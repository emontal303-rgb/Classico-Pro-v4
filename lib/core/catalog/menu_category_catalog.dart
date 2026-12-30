import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:flutter/material.dart';

/// Definition of one of the 15 smart menu categories matching
/// `docs/FEATURE_AUDIT_V3.md` §6 (`MenuView.vue`).
class MenuCategoryDef {
  const MenuCategoryDef({
    required this.key,
    required this.label,
    required this.icon,
    required this.keywords,
  });

  final String key;
  final String label;
  final AppIcon icon;
  final List<String> keywords;
}

abstract final class MenuCategoryCatalog {
  static const List<MenuCategoryDef> categories = <MenuCategoryDef>[
    MenuCategoryDef(
      key: 'waffle',
      label: 'وافل',
      icon: AppIcons.catWaffle,
      keywords: <String>['وافل', 'waffle'],
    ),
    MenuCategoryDef(
      key: 'pancake',
      label: 'بان كيك',
      icon: AppIcons.catPancake,
      keywords: <String>['بان كيك', 'كريب', 'pancake', 'crepe'],
    ),
    MenuCategoryDef(
      key: 'sandwich',
      label: 'ساندوتش',
      icon: AppIcons.catSandwich,
      keywords: <String>['ساندوتش', 'برجر', 'بطاطس', 'توست', 'sandwich', 'burger', 'toast'],
    ),
    MenuCategoryDef(
      key: 'strop',
      label: 'ستروب وسبشيال',
      icon: AppIcons.catDrink,
      keywords: <String>['ستروب', 'سبشيال', 'strop', 'special', 'soda'],
    ),
    MenuCategoryDef(
      key: 'mojito',
      label: 'موهيتو',
      icon: AppIcons.catDrink,
      keywords: <String>['موهيتو', 'مخيتو', 'mojito', 'صن شاين'],
    ),
    MenuCategoryDef(
      key: 'cans',
      label: 'كانز ومشروبات غازية',
      icon: AppIcons.catCan,
      keywords: <String>['كانز', 'بيبسي', 'كولا', 'سفن', 'ميرندا', 'فانتا', 'ريد بول', 'pepsi', 'cola', 'can'],
    ),
    MenuCategoryDef(
      key: 'indomie',
      label: 'إندومي ونودلز',
      icon: AppIcons.catNoodles,
      keywords: <String>['اندومي', 'إندومي', 'نودلز', 'indomie', 'noodles'],
    ),
    MenuCategoryDef(
      key: 'milkshake',
      label: 'ميلك شيك ولبن',
      icon: AppIcons.catMilk,
      keywords: <String>['ميلك', 'شيك', 'حليب', 'لبن', 'milkshake', 'shake', 'milk'],
    ),
    MenuCategoryDef(
      key: 'ice',
      label: 'آيس وسموذي',
      icon: AppIcons.catIce,
      keywords: <String>['ايس', 'آيس', 'سموذي', 'فرابيه', 'ice', 'smoothie', 'frappe'],
    ),
    MenuCategoryDef(
      key: 'juice',
      label: 'عصائر طبيعية',
      icon: AppIcons.catJuice,
      keywords: <String>['عصير', 'مانجو', 'فراولة', 'ليمون', 'برتقال', 'جوافة', 'juice', 'mango'],
    ),
    MenuCategoryDef(
      key: 'coffee',
      label: 'قهوة ومشروبات ساخنة',
      icon: AppIcons.catCoffee,
      keywords: <String>['قهوة', 'قهوه', 'نسكافيه', 'اسبريسو', 'كابتشينو', 'لاتيه', 'موكا', 'سحلب', 'هوت', 'coffee', 'latte'],
    ),
    MenuCategoryDef(
      key: 'tea',
      label: 'شاي وأعشاب',
      icon: AppIcons.catTea,
      keywords: <String>['شاي', 'نعناع', 'ينسون', 'يانسون', 'كركديه', 'جنزبيل', 'قرفة', 'tea', 'mint'],
    ),
    MenuCategoryDef(
      key: 'water',
      label: 'مياه',
      icon: AppIcons.catWater,
      keywords: <String>['مياه', 'ميه', 'ماء', 'water'],
    ),
    MenuCategoryDef(
      key: 'shisha',
      label: 'شيشة ومعسل',
      icon: AppIcons.catShisha,
      keywords: <String>['شيشة', 'شيشه', 'معسل', 'تفاحتين', 'حجر', 'فحم', 'shisha', 'hookah'],
    ),
    MenuCategoryDef(
      key: 'gaming',
      label: 'ألعاب وصالة',
      icon: AppIcons.catGaming,
      keywords: <String>['بلايستيشن', 'بلياردو', 'تنس', 'دراع', 'ذراع', 'لعبة', 'ps4', 'ps5', 'gaming'],
    ),
  ];

  static const MenuCategoryDef fallback = MenuCategoryDef(
    key: 'other',
    label: 'أخرى',
    icon: AppIcons.tag,
    keywords: <String>[],
  );

  static MenuCategoryDef byKey(String key) {
    for (final MenuCategoryDef c in categories) {
      if (c.key == key) return c;
    }
    return fallback;
  }

  /// Infers the best matching category key from an Arabic or English item name.
  static String inferKeyFromName(String name) {
    final String normalized = name.trim().toLowerCase();
    for (final MenuCategoryDef def in categories) {
      for (final String kw in def.keywords) {
        if (normalized.contains(kw)) return def.key;
      }
    }
    return 'other';
  }

  static Color accentColor(AppTokens tokens, String categoryKey) {
    return switch (categoryKey) {
      'coffee' || 'tea' => tokens.warning,
      'cans' || 'water' || 'ice' => tokens.info,
      'juice' || 'mojito' || 'milkshake' => tokens.success,
      'shisha' || 'gaming' => tokens.purple,
      'waffle' || 'pancake' || 'sandwich' || 'indomie' => tokens.accent,
      _ => tokens.textSecondary,
    };
  }
}
