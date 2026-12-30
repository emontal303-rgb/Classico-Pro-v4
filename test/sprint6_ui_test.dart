import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/security/license_service.dart';
import 'package:classico_pro/core/security/rbac_catalog.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/presentation/desktop/archive/desktop_archive_view.dart';
import 'package:classico_pro/presentation/desktop/settings/desktop_settings_view.dart';
import 'package:classico_pro/presentation/desktop/theme/desktop_tokens.dart';
import 'package:classico_pro/presentation/mobile/archive/mobile_archive_view.dart';
import 'package:classico_pro/presentation/mobile/settings/mobile_settings_view.dart';
import 'package:classico_pro/presentation/mobile/theme/mobile_tokens.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _ActiveLicenseNotifier extends LicenseService {
  @override
  LicenseState build() => const LicenseState(
    isHydrating: false,
    status: LicenseStatus.licensedActive,
    deviceSerial: 'CP-WIN-TEST-S6',
    businessName: 'Classico Test',
  );
}

class _AdminSessionNotifier extends ActiveStaffSessionController {
  @override
  StaffSession? build() => StaffSession(
    userId: 'u-admin',
    tenantId: 't-ui',
    branchId: 'b-ui',
    username: 'admin',
    displayName: 'أحمد المدير',
    role: 'admin',
    isProtectedAdmin: true,
    businessName: 'Classico Test',
    permissions: RbacCatalog.allFull(),
    hasPin: false,
  );
}

Future<AppDatabase> _createSeededDb() async {
  final AppDatabase db = AppDatabase(NativeDatabase.memory());
  final DateTime now = DateTime.utc(2026, 12, 15, 10, 0);
  await db.into(db.tenants).insert(
    TenantsCompanion.insert(
      id: 't-ui',
      businessName: const Value<String>('Classico Test'),
      masterDeviceSerial: 'CP-WIN-TEST-S6',
      createdAt: Value<DateTime>(now),
      updatedAt: Value<DateTime>(now),
    ),
  );
  await db.into(db.branches).insert(
    BranchesCompanion.insert(
      id: 'b-ui',
      tenantId: 't-ui',
      name: 'الفرع الرئيسي',
      isMain: const Value<bool>(true),
      createdAt: Value<DateTime>(now),
      updatedAt: Value<DateTime>(now),
    ),
  );
  await db.into(db.users).insert(
    UsersCompanion.insert(
      id: 'u-admin',
      tenantId: 't-ui',
      branchId: const Value<String?>('b-ui'),
      username: 'admin',
      displayName: const Value<String>('أحمد المدير'),
      passwordHash: 'hash',
      role: const Value<String>('admin'),
      isProtectedAdmin: const Value<bool>(true),
      createdAt: Value<DateTime>(now),
      updatedAt: Value<DateTime>(now),
    ),
  );
  return db;
}

ThemeData _desktopTheme(ThemeMode mode) => DesktopDesignSystem.buildTheme(
  mode == ThemeMode.dark ? AppTokens.dark : AppTokens.light,
);

ThemeData _mobileTheme(ThemeMode mode) => MobileDesignSystem.buildTheme(
  mode == ThemeMode.dark ? AppTokens.dark : AppTokens.light,
);

void main() {
  testWidgets('Desktop Archive & Settings render cleanly at 1280x720 (Dark & Light)', (
    WidgetTester tester,
  ) async {
    final AppDatabase db = await _createSeededDb();
    addTearDown(db.close);
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    for (final ThemeMode mode in const <ThemeMode>[ThemeMode.dark, ThemeMode.light]) {
      final ThemeData theme = _desktopTheme(mode);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            licenseProvider.overrideWith(_ActiveLicenseNotifier.new),
            activeStaffSessionProvider.overrideWith(_AdminSessionNotifier.new),
          ],
          child: MaterialApp(
            theme: theme,
            home: const Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(body: DesktopArchiveView()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('الأجهزة'), findsWidgets);
      expect(find.text('الشامل'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            licenseProvider.overrideWith(_ActiveLicenseNotifier.new),
            activeStaffSessionProvider.overrideWith(_AdminSessionNotifier.new),
          ],
          child: MaterialApp(
            theme: theme,
            home: const Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(body: DesktopSettingsView()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('الموظفون'), findsOneWidget);
      expect(find.text('ذكاء الأعمال (BI)'), findsOneWidget);
      expect(find.text('اشتراكي'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Mobile Archive & Settings render cleanly at 360x780 (Dark & Light)', (
    WidgetTester tester,
  ) async {
    final AppDatabase db = await _createSeededDb();
    addTearDown(db.close);
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    for (final ThemeMode mode in const <ThemeMode>[ThemeMode.dark, ThemeMode.light]) {
      final ThemeData theme = _mobileTheme(mode);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            licenseProvider.overrideWith(_ActiveLicenseNotifier.new),
            activeStaffSessionProvider.overrideWith(_AdminSessionNotifier.new),
          ],
          child: MaterialApp(
            theme: theme,
            home: const Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(body: MobileArchiveView()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('الشامل'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            licenseProvider.overrideWith(_ActiveLicenseNotifier.new),
            activeStaffSessionProvider.overrideWith(_AdminSessionNotifier.new),
          ],
          child: MaterialApp(
            theme: theme,
            home: const Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(body: MobileSettingsView()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('الموظفون'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
