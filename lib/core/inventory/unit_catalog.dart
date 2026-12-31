import 'package:classico_pro/core/accounting/scaled_qty.dart';
import 'package:classico_pro/core/icons/app_icons.dart';

/// Display unit descriptor mapped onto one of the 3 exact storage base units
/// (`g`, `ml`, `pcs`) so Drift & Supabase `CHECK` constraints stay 100% intact.
class DisplayUnitDef {
  const DisplayUnitDef({
    required this.key,
    required this.label,
    required this.pluralLabel,
    required this.baseUnit,
    required this.icon,
    required this.defaultMinHint,
    required this.defaultRecipeQty,
  });

  final String key;
  final String label;
  final String pluralLabel;
  final String baseUnit;
  final AppIcon icon;
  final String defaultMinHint;
  final String defaultRecipeQty;
}

/// Purchase/action unit option for stock inflows & waste.
class PurchaseUnitOption {
  const PurchaseUnitOption({
    required this.key,
    required this.label,
    required this.unitCode,
    this.requiresPackSize = false,
    this.fixedMultiplier = 1,
    this.defaultPackSize = 20,
  });

  final String key;
  final String label;
  final String unitCode;
  final bool requiresPackSize;
  final int fixedMultiplier;
  final int defaultPackSize;
}

/// Single source of truth for inventory display units, Arabic labels, pack
/// purchase conversions, and clean quantity formatting.
abstract final class UnitCatalog {
  static const List<DisplayUnitDef> units = <DisplayUnitDef>[
    DisplayUnitDef(
      key: 'bag',
      label: 'فتلة',
      pluralLabel: 'فتلات',
      baseUnit: 'pcs',
      icon: AppIcons.catTea,
      defaultMinHint: '10',
      defaultRecipeQty: '1',
    ),
    DisplayUnitDef(
      key: 'g',
      label: 'جرام',
      pluralLabel: 'جرام',
      baseUnit: 'g',
      icon: AppIcons.scale,
      defaultMinHint: '100',
      defaultRecipeQty: '10',
    ),
    DisplayUnitDef(
      key: 'ml',
      label: 'مل',
      pluralLabel: 'مل',
      baseUnit: 'ml',
      icon: AppIcons.drop,
      defaultMinHint: '250',
      defaultRecipeQty: '50',
    ),
    DisplayUnitDef(
      key: 'pcs',
      label: 'قطعة',
      pluralLabel: 'قطع',
      baseUnit: 'pcs',
      icon: AppIcons.packageBox,
      defaultMinHint: '6',
      defaultRecipeQty: '1',
    ),
    DisplayUnitDef(
      key: 'cup',
      label: 'كوب',
      pluralLabel: 'أكواب',
      baseUnit: 'pcs',
      icon: AppIcons.catDrink,
      defaultMinHint: '20',
      defaultRecipeQty: '1',
    ),
    DisplayUnitDef(
      key: 'sachet',
      label: 'كيس / باكت',
      pluralLabel: 'أكياس',
      baseUnit: 'pcs',
      icon: AppIcons.shoppingCart,
      defaultMinHint: '10',
      defaultRecipeQty: '1',
    ),
    DisplayUnitDef(
      key: 'bottle',
      label: 'زجاجة',
      pluralLabel: 'زجاجات',
      baseUnit: 'pcs',
      icon: AppIcons.catCan,
      defaultMinHint: '6',
      defaultRecipeQty: '1',
    ),
    DisplayUnitDef(
      key: 'box',
      label: 'علبة',
      pluralLabel: 'علب',
      baseUnit: 'pcs',
      icon: AppIcons.packageBox,
      defaultMinHint: '2',
      defaultRecipeQty: '1',
    ),
    DisplayUnitDef(
      key: 'slice',
      label: 'شريحة',
      pluralLabel: 'شرائح',
      baseUnit: 'pcs',
      icon: AppIcons.catSandwich,
      defaultMinHint: '5',
      defaultRecipeQty: '1',
    ),
    DisplayUnitDef(
      key: 'spoon',
      label: 'ملعقة',
      pluralLabel: 'ملاعق',
      baseUnit: 'pcs',
      icon: AppIcons.catCoffee,
      defaultMinHint: '20',
      defaultRecipeQty: '1',
    ),
    DisplayUnitDef(
      key: 'shot',
      label: 'شوت',
      pluralLabel: 'شوت',
      baseUnit: 'pcs',
      icon: AppIcons.flame,
      defaultMinHint: '10',
      defaultRecipeQty: '1',
    ),
  ];

  static DisplayUnitDef byKey(String? key, {String fallbackBaseUnit = 'pcs'}) {
    if (key != null && key.isNotEmpty) {
      for (final DisplayUnitDef u in units) {
        if (u.key == key) return u;
      }
    }
    for (final DisplayUnitDef u in units) {
      if (u.key == fallbackBaseUnit) return u;
    }
    return units.firstWhere((DisplayUnitDef u) => u.key == 'pcs');
  }

  static String labelFor(String? displayKey, String baseUnit) =>
      byKey(displayKey, fallbackBaseUnit: baseUnit).label;

  /// Purchase unit options tailored to the ingredient's base & display unit.
  static List<PurchaseUnitOption> purchaseOptionsFor(
    String? displayKey,
    String baseUnit,
  ) {
    final DisplayUnitDef def = byKey(displayKey, fallbackBaseUnit: baseUnit);
    switch (def.baseUnit) {
      case 'g':
        return const <PurchaseUnitOption>[
          PurchaseUnitOption(key: 'g', label: 'جرام (g)', unitCode: 'g'),
          PurchaseUnitOption(
            key: 'kg',
            label: 'كيلو (1,000 جرام)',
            unitCode: 'kg',
            fixedMultiplier: 1000,
          ),
          PurchaseUnitOption(
            key: 'pack',
            label: 'كيس / علبة بوزن محدد',
            unitCode: 'g',
            requiresPackSize: true,
            defaultPackSize: 250,
          ),
        ];
      case 'ml':
        return const <PurchaseUnitOption>[
          PurchaseUnitOption(key: 'ml', label: 'مل (ml)', unitCode: 'ml'),
          PurchaseUnitOption(
            key: 'l',
            label: 'لتر (1,000 مل)',
            unitCode: 'l',
            fixedMultiplier: 1000,
          ),
          PurchaseUnitOption(
            key: 'pack',
            label: 'عبوة / زجاجة بحجم محدد',
            unitCode: 'ml',
            requiresPackSize: true,
            defaultPackSize: 1000,
          ),
        ];
      default:
        return <PurchaseUnitOption>[
          PurchaseUnitOption(
            key: 'pcs',
            label: def.label,
            unitCode: 'pcs',
          ),
          PurchaseUnitOption(
            key: 'pack',
            label: 'علبة / باكت (تتضمن عدة ${def.pluralLabel})',
            unitCode: 'pack',
            requiresPackSize: true,
            defaultPackSize: def.key == 'bag' ? 20 : 24,
          ),
          PurchaseUnitOption(
            key: 'dozen',
            label: 'دستة (12 ${def.label})',
            unitCode: 'dozen',
            fixedMultiplier: 12,
          ),
        ];
    }
  }

  /// Waste unit options (subset without box/pack ambiguity).
  static List<PurchaseUnitOption> wasteOptionsFor(
    String? displayKey,
    String baseUnit,
  ) {
    final DisplayUnitDef def = byKey(displayKey, fallbackBaseUnit: baseUnit);
    switch (def.baseUnit) {
      case 'g':
        return const <PurchaseUnitOption>[
          PurchaseUnitOption(key: 'g', label: 'جرام (g)', unitCode: 'g'),
          PurchaseUnitOption(
            key: 'kg',
            label: 'كيلو (1,000 جرام)',
            unitCode: 'kg',
            fixedMultiplier: 1000,
          ),
        ];
      case 'ml':
        return const <PurchaseUnitOption>[
          PurchaseUnitOption(key: 'ml', label: 'مل (ml)', unitCode: 'ml'),
          PurchaseUnitOption(
            key: 'l',
            label: 'لتر (1,000 مل)',
            unitCode: 'l',
            fixedMultiplier: 1000,
          ),
        ];
      default:
        return <PurchaseUnitOption>[
          PurchaseUnitOption(key: 'pcs', label: def.label, unitCode: 'pcs'),
        ];
    }
  }

  /// Formats a scaled quantity (`×10,000`) cleanly without ugly trailing zeros
  /// (e.g., `40.0000` → `40`, `12.5000` → `12.5`, `1.2500` → `1.25`).
  static String formatQty(int scaled) {
    final bool neg = scaled < 0;
    final int absVal = scaled.abs();
    final int whole = absVal ~/ ScaledQty.scale;
    final int frac = absVal % ScaledQty.scale;
    final String wholeStr = _addThousands(whole.toString());
    if (frac == 0) {
      return '${neg ? '-' : ''}$wholeStr';
    }
    final String fracTrim = frac
        .toString()
        .padLeft(4, '0')
        .replaceFirst(RegExp(r'0+$'), '');
    return '${neg ? '-' : ''}$wholeStr.$fracTrim';
  }

  /// Formats `qty` with its unit label (e.g., `40 فتلة`).
  static String formatWithUnit(
    int scaled,
    String? displayKey,
    String baseUnit,
  ) => '${formatQty(scaled)} ${labelFor(displayKey, baseUnit)}';

  static String _addThousands(String digits) {
    if (digits.length <= 3) return digits;
    final StringBuffer sb = StringBuffer();
    for (int i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) sb.write(',');
      sb.write(digits[i]);
    }
    return sb.toString();
  }
}
