import 'package:classico_pro/app/app_providers.dart';
import 'package:classico_pro/app/app_shell_router.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/operations/auth_controller.dart';
import 'package:classico_pro/core/security/hardware_id_service.dart';
import 'package:classico_pro/core/security/license_service.dart';
import 'package:classico_pro/core/security/secure_kv_store.dart';
import 'package:classico_pro/core/ui_services/connectivity_service.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeConnectivity extends ConnectivityController {
  @override
  ConnectionSnapshot build() => ConnectionSnapshot(
    kind: ConnectionStatusKind.online,
    lastCheckedAt: DateTime.utc(2026, 12, 29),
    transportLabel: 'واي فاي',
  );

  @override
  Future<void> refresh() async {}
}

Future<ProviderContainer> _seededContainer() async {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final AppDatabase db = AppDatabase(NativeDatabase.memory());
  final ProviderContainer container = ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      connectivityProvider.overrideWith(_FakeConnectivity.new),
      secureKvStoreProvider.overrideWithValue(MemorySecureKvStore()),
      hardwareIdServiceProvider.overrideWithValue(
        HardwareIdService(rawEntropyOverride: () async => 'S5-UI-TEST-HW'),
      ),
    ],
  );
  await container.read(licenseProvider.notifier).initialize();
  await container.read(authProvider.notifier).completeFirstRunSetup(
    businessName: 'Classico UI',
    adminDisplayName: 'أيمن',
    username: 'admin',
    password: 'password123',
    pin: '1234',
  );
  return container;
}

void main() {
  testWidgets(
    'Desktop Sprint 5 screens render at 1280x720 in Dark & Light with devices_reference.jpg parity',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final ProviderContainer container =
          (await tester.runAsync(_seededContainer))!;
      addTearDown(() async {
        final AppDatabase db = container.read(appDatabaseProvider);
        container.dispose();
        await db.close();
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const AppShellRouter(
            isDesktopOverride: true,
            enableWindowManager: false,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      // Exact devices_reference.jpg controls + dynamic pricing dropdown above سعر الساعة
      expect(find.text('إعدادات الجهاز'), findsOneWidget);
      expect(find.text('نوع الجهاز / الفئة'), findsOneWidget);
      expect(find.text('سعر الساعة'), findsOneWidget);
      expect(find.text('ركن الطلبات'), findsOneWidget);
      expect(find.text('إضافة PlayStation'), findsOneWidget);
      expect(find.text('إضافة ترابيزة'), findsOneWidget);
      expect(find.text('أخرى'), findsOneWidget);
      expect(find.text('البطولات'), findsOneWidget);
      expect(find.text('PlayStation 1'), findsWidgets);

      // Navigate across all 5 Sprint 5 Desktop modules in both Dark and Light.
      for (final ThemeMode mode in const <ThemeMode>[ThemeMode.dark, ThemeMode.light]) {
        container.read(themeModeProvider.notifier).setMode(mode);
        for (final (String tab, String sentinel) in const <(String, String)>[
          ('الأجهزة', 'إعدادات الجهاز'),
          ('الصالة', 'فتح فاتورة / طاولة'),
          ('العملاء', 'إجمالي تحصيل اليوم'),
          ('المصروفات', 'تسجيل هالك'),
          ('الأصناف', 'تسعير الأجهزة'),
        ]) {
          await tester.tap(find.text(tab).first);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));
          expect(find.text(sentinel), findsWidgets, reason: '$tab ($mode)');
          expect(tester.takeException(), isNull, reason: '$tab ($mode)');
        }
      }
    },
  );

  testWidgets(
    'Mobile Sprint 5 screens render at 360x780 in Dark & Light with zero overflows',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final ProviderContainer container =
          (await tester.runAsync(_seededContainer))!;
      addTearDown(() async {
        final AppDatabase db = container.read(appDatabaseProvider);
        container.dispose();
        await db.close();
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const AppShellRouter(isDesktopOverride: false),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('PlayStation 1'), findsOneWidget);
      expect(find.text('بدء الجلسة'), findsWidgets);

      for (final ThemeMode mode in const <ThemeMode>[ThemeMode.dark, ThemeMode.light]) {
        container.read(themeModeProvider.notifier).setMode(mode);
        await tester.tap(find.text('الصالة').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        await tester.tap(find.text('العملاء').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        await tester.tap(find.text('المزيد').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text('قائمة الأسعار').last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await tester.tap(find.text('المزيد').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text('المصروفات').last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        await tester.tap(find.text('الأجهزة').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 150));
        expect(tester.takeException(), isNull, reason: 'Mobile ($mode)');
      }
    },
  );
}
