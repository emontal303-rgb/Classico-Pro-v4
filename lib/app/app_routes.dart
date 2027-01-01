import 'package:classico_pro/core/icons/app_icons.dart';

/// Pure metadata for the 9 core Classico Pro destinations.
enum AppSection {
  home,
  monitoring,
  lounge,
  customers,
  expenses,
  archive,
  menu,
  gamepad,
  settings,
}

class AppDestination {
  const AppDestination({
    required this.section,
    required this.path,
    required this.label,
    required this.shortLabel,
    required this.description,
    required this.targetSprint,
    required this.shortcutLabel,
    required this.regularIcon,
    required this.activeIcon,
    required this.showInMobileBottomBar,
  });

  final AppSection section;
  final String path;
  final String label;
  final String shortLabel;
  final String description;
  final String targetSprint;
  final String shortcutLabel;
  final AppIcon regularIcon;
  final AppIcon activeIcon;
  final bool showInMobileBottomBar;
}

abstract final class AppRoutes {
  static const String home = '/home';
  static const String monitoring = '/monitoring';
  static const String lounge = '/lounge';
  static const String customers = '/customers';
  static const String expenses = '/expenses';
  static const String archive = '/archive';
  static const String menu = '/menu';
  static const String gamepad = '/gamepad';
  static const String settings = '/settings';

  /// Ordered right-to-left (RTL) starting with `الرئيسية`.
  static const List<AppDestination> destinations = <AppDestination>[
    AppDestination(
      section: AppSection.home,
      path: home,
      label: 'الرئيسية',
      shortLabel: 'الرئيسية',
      description: 'لوحة التحكم التنفيذية وملخص اليوم والرسوم البيانية.',
      targetSprint: 'Sprint 9',
      shortcutLabel: 'F1',
      regularIcon: AppIcons.homeRegular,
      activeIcon: AppIcons.homeActive,
      showInMobileBottomBar: true,
    ),
    AppDestination(
      section: AppSection.monitoring,
      path: monitoring,
      label: 'الأجهزة',
      shortLabel: 'الأجهزة',
      description: 'مراقبة غرف البلايستيشن والترابيزات والعدادات والتسعير.',
      targetSprint: 'Sprint 5',
      shortcutLabel: 'F2',
      regularIcon: AppIcons.monitoringRegular,
      activeIcon: AppIcons.monitoringActive,
      showInMobileBottomBar: true,
    ),
    AppDestination(
      section: AppSection.lounge,
      path: lounge,
      label: 'الصالة',
      shortLabel: 'الصالة',
      description: 'فواتير الكافيه والطاولات والطلبات السريعة والترحيل.',
      targetSprint: 'Sprint 5',
      shortcutLabel: 'F3',
      regularIcon: AppIcons.loungeRegular,
      activeIcon: AppIcons.loungeActive,
      showInMobileBottomBar: true,
    ),
    AppDestination(
      section: AppSection.customers,
      path: customers,
      label: 'حسابات العملاء',
      shortLabel: 'العملاء',
      description: 'دليل العملاء الموحد والآجل وكشوف الحسابات والسداد.',
      targetSprint: 'Sprint 5',
      shortcutLabel: 'F4',
      regularIcon: AppIcons.customersRegular,
      activeIcon: AppIcons.customersActive,
      showInMobileBottomBar: true,
    ),
    AppDestination(
      section: AppSection.expenses,
      path: expenses,
      label: 'المصروفات',
      shortLabel: 'المصروفات',
      description: 'المصروفات التشغيلية ومشتريات الخامات والهالك.',
      targetSprint: 'Sprint 5',
      shortcutLabel: 'F5',
      regularIcon: AppIcons.expensesRegular,
      activeIcon: AppIcons.expensesActive,
      showInMobileBottomBar: false,
    ),
    AppDestination(
      section: AppSection.archive,
      path: archive,
      label: 'الأرشيف',
      shortLabel: 'الأرشيف',
      description: 'الأرشيف الشامل بـ 7 تبويبات وبحث سريع بالـ Keyset.',
      targetSprint: 'Sprint 6',
      shortcutLabel: 'F6',
      regularIcon: AppIcons.archiveRegular,
      activeIcon: AppIcons.archiveActive,
      showInMobileBottomBar: false,
    ),
    AppDestination(
      section: AppSection.menu,
      path: menu,
      label: 'قائمة الأسعار',
      shortLabel: 'الأصناف',
      description: 'الأصناف والخامات بالجرام ووصفات BOM وتكلفة الكوب.',
      targetSprint: 'Sprint 5',
      shortcutLabel: 'F7',
      regularIcon: AppIcons.menuRegular,
      activeIcon: AppIcons.menuActive,
      showInMobileBottomBar: false,
    ),
    AppDestination(
      section: AppSection.gamepad,
      path: gamepad,
      label: 'فحص الأذرع',
      shortLabel: 'الأذرع',
      description: 'تشخيص أذرع التحكم وقياس الانحراف والاهتزاز والشهادة.',
      targetSprint: 'Sprint 7',
      shortcutLabel: 'F8',
      regularIcon: AppIcons.gamepadRegular,
      activeIcon: AppIcons.gamepadActive,
      showInMobileBottomBar: false,
    ),
    AppDestination(
      section: AppSection.settings,
      path: settings,
      label: 'لوحة الإدارة',
      shortLabel: 'الإدارة',
      description: 'الموظفون والتقارير والـ BI والنسخ الاحتياطي والاشتراك.',
      targetSprint: 'Sprint 6',
      shortcutLabel: 'F9',
      regularIcon: AppIcons.settingsRegular,
      activeIcon: AppIcons.settingsActive,
      showInMobileBottomBar: false,
    ),
  ];

  static final List<AppDestination> mobilePrimary = destinations
      .where((AppDestination d) => d.showInMobileBottomBar)
      .toList(growable: false);

  static final List<AppDestination> mobileSecondary = destinations
      .where((AppDestination d) => !d.showInMobileBottomBar)
      .toList(growable: false);

  static AppDestination byIndex(int index) {
    if (index < 0 || index >= destinations.length) {
      return destinations.first;
    }
    return destinations[index];
  }
}
