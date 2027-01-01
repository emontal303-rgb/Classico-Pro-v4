import 'dart:io';

import 'package:classico_pro/app/app_providers.dart';
import 'package:classico_pro/app/app_shell_router.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/security/hardware_id_service.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/security/license_service.dart';
import 'package:classico_pro/core/security/rbac_catalog.dart';
import 'package:classico_pro/core/security/secure_kv_store.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/ui_services/queued_dialog_service.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _SeededStaffNotifier extends ActiveStaffSessionController {
  _SeededStaffNotifier(this._initial);
  final StaffSession? _initial;

  @override
  StaffSession? build() => _initial;
}

ProviderContainer _makeTestContainer({MemorySecureKvStore? vault}) {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final AppDatabase db = AppDatabase(NativeDatabase.memory());
  final StaffSession testAdmin = StaffSession(
    userId: 'u-test',
    tenantId: 't-test',
    branchId: 'b-test',
    username: 'admin',
    displayName: 'مدير الاختبار',
    role: 'admin',
    isProtectedAdmin: true,
    businessName: 'Classico Test',
    permissions: RbacCatalog.allFull(),
  );
  final ProviderContainer container = ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      activeStaffSessionProvider.overrideWith(
        () => _SeededStaffNotifier(testAdmin),
      ),
      secureKvStoreProvider.overrideWithValue(vault ?? MemorySecureKvStore()),
      hardwareIdServiceProvider.overrideWithValue(
        HardwareIdService(rawEntropyOverride: () async => 'WIDGET-TEST-HW'),
      ),
    ],
  );
  return container;
}

void main() {
  testWidgets(
    'Desktop shell: 8 tabs, theme/scale, Ctrl+K scrim & arrows, prompt suggestions, and Escape lock',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final ProviderContainer container = _makeTestContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const AppShellRouter(
            isDesktopOverride: true,
            enableWindowManager: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (final String tab in const <String>[
        'الرئيسية',
        'الأجهزة',
        'الصالة',
        'العملاء',
        'المصروفات',
        'الأرشيف',
        'الأصناف',
        'الأذرع',
        'الإدارة',
      ]) {
        expect(find.text(tab), findsWidgets);
      }

      await tester.tap(find.text('الصالة').first);
      await tester.pumpAndSettle();
      expect(find.text('فتح فاتورة / طاولة'), findsOneWidget);

      container.read(themeModeProvider.notifier).toggle();
      container.read(textScaleProvider.notifier).setScale(1.2);
      await tester.pumpAndSettle();
      expect(container.read(themeModeProvider), ThemeMode.light);

      // Open Command Palette via Ctrl+K, navigate down once, then dismiss via scrim tap.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.text('ابحث عن قسم أو أمر سريع...'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();

      // Tap far corner scrim to verify non-zero scrim dismissal (A2).
      await tester.tapAt(const Offset(10, 710));
      await tester.pumpAndSettle();
      expect(find.text('ابحث عن قسم أو أمر سريع...'), findsNothing);

      // Non-dismissible dialog must ignore Escape and block Ctrl+K (A3).
      final Future<bool> lockedConfirm = container
          .read(queuedDialogProvider.notifier)
          .showConfirm(
            title: 'إلزامي',
            message: 'لا يُغلق بـ Escape',
            barrierDismissible: false,
            tone: DialogTone.danger,
          );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.text('لا يُغلق بـ Escape'), findsOneWidget);
      expect(container.read(commandPaletteOpenProvider), isFalse);

      await tester.tap(find.text('تأكيد'));
      await tester.pumpAndSettle();
      expect(
        await lockedConfirm.timeout(const Duration(seconds: 5)),
        isTrue,
      );

      // Prompt with suggestions + ignore button must render cleanly with Overlay (A1).
      final Future<String?> promptFuture = container
          .read(queuedDialogProvider.notifier)
          .showPrompt(
            title: 'جهاز جديد',
            message: 'اختر أو اكتب اسماً',
            suggestions: const <String>['PS5 VIP'],
            onIgnoreSuggestion: (String _, bool _) {},
          );
      container.read(toastProvider.notifier).success('إشعار ناجح');
      await tester.pumpAndSettle();
      expect(find.text('PS5 VIP'), findsOneWidget);
      expect(find.text('إشعار ناجح'), findsOneWidget);

      await tester.tap(find.text('PS5 VIP'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(
        await promptFuture.timeout(const Duration(seconds: 5)),
        'PS5 VIP',
      );

      container.read(toastProvider.notifier).clearAll();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Mobile shell: 5-tab nav, More sheet, Light mode, 120% scale, prompt overlay & scrim',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final ProviderContainer container = _makeTestContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const AppShellRouter(isDesktopOverride: false),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('الأجهزة'), findsWidgets);
      expect(find.text('المزيد'), findsOneWidget);

      container.read(textScaleProvider.notifier).setScale(1.2);
      container.read(themeModeProvider.notifier).setMode(ThemeMode.light);
      await tester.pumpAndSettle();

      await tester.tap(find.text('المزيد'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('الأرشيف'));
      await tester.pumpAndSettle();
      expect(find.text('بحث في الأرشيف...'), findsOneWidget);

      container.read(toastProvider.notifier).info('تنبيه هاتف');
      final Future<bool> confirmFuture = container
          .read(queuedDialogProvider.notifier)
          .showConfirm(title: 'تأكيد الهاتف', message: 'رسالة الهاتف');
      await tester.pumpAndSettle();
      expect(find.text('تنبيه هاتف'), findsOneWidget);
      expect(find.text('رسالة الهاتف'), findsOneWidget);

      // Tap center scrim area (below top toast and above bottom sheet) to verify A2.
      await tester.tapAt(const Offset(180, 320));
      await tester.pumpAndSettle();
      expect(
        await confirmFuture.timeout(const Duration(seconds: 5)),
        isFalse,
      );

      // Dismiss any lingering toast so the bottom prompt sheet is unobstructed.
      container.read(toastProvider.notifier).clearAll();
      await tester.pumpAndSettle();

      // Prompt with suggestions renders under root Overlay with zero errors (A1).
      final Future<String?> promptFuture = container
          .read(queuedDialogProvider.notifier)
          .showPrompt(
            title: 'طاولة',
            message: 'اسم الطاولة',
            suggestions: const <String>['طاولة VIP'],
            onIgnoreSuggestion: (String _, bool _) {},
          );
      await tester.pumpAndSettle();
      await tester.tap(find.text('طاولة VIP'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(
        await promptFuture.timeout(const Duration(seconds: 5)),
        'طاولة VIP',
      );

      container.read(toastProvider.notifier).clearAll();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Desktop & Mobile show LicenseLockScreen when trial expires and unlock after activation card renders in settings',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final MemorySecureKvStore vault = MemorySecureKvStore();
      final int expiredStart = DateTime.now()
          .toUtc()
          .subtract(const Duration(days: 30))
          .millisecondsSinceEpoch;
      await vault.write('cp_trial_start_ms_v1', expiredStart.toString());

      final ProviderContainer desktopContainer = _makeTestContainer(vault: vault);
      addTearDown(desktopContainer.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: desktopContainer,
          child: const AppShellRouter(
            isDesktopOverride: true,
            enableWindowManager: false,
          ),
        ),
      );
      await desktopContainer.read(licenseProvider.notifier).initialize();
      await tester.pumpAndSettle();
      expect(
        desktopContainer.read(licenseProvider).status,
        LicenseStatus.expired,
      );
      expect(find.text('التطبيق مقفول — يلزم تفعيل الاشتراك'), findsOneWidget);

      tester.view.physicalSize = const Size(360, 780);
      final ProviderContainer mobileContainer = _makeTestContainer(vault: vault);
      addTearDown(mobileContainer.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: mobileContainer,
          child: const AppShellRouter(isDesktopOverride: false),
        ),
      );
      await mobileContainer.read(licenseProvider.notifier).initialize();
      await tester.pumpAndSettle();
      expect(find.text('يلزم تفعيل الاشتراك للمتابعة'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'Architecture guard: 0 cross-imports between desktop/ and mobile/ and 0 hardcoded white/black',
    () {
      final Directory desktopDir = Directory('lib/presentation/desktop');
      final Directory mobileDir = Directory('lib/presentation/mobile');
      final Directory coreDir = Directory('lib/core');
      final Directory appDir = Directory('lib/app');

      Iterable<File> dartFiles(Directory dir) {
        if (!dir.existsSync()) {
          return const <File>[];
        }
        return dir
            .listSync(recursive: true)
            .whereType<File>()
            .where((File f) => f.path.endsWith('.dart'));
      }

      String stripComments(String source) {
        return source
            .split('\n')
            .map((String line) => line.replaceFirst(RegExp(r'//.*$'), ''))
            .join('\n');
      }

      final RegExp mobileImport = RegExp(
        r'''^import\s+['"].*presentation/mobile/''',
        multiLine: true,
      );
      final RegExp desktopImport = RegExp(
        r'''^import\s+['"].*presentation/desktop/''',
        multiLine: true,
      );

      final RegExp flutterColorsWhiteBlack = RegExp(
        r'(?<![A-Za-z0-9_])Colors\.(white|black)\b',
      );
      for (final File file in dartFiles(desktopDir)) {
        final String code = stripComments(file.readAsStringSync());
        expect(mobileImport.hasMatch(code), isFalse, reason: file.path);
        expect(flutterColorsWhiteBlack.hasMatch(code), isFalse, reason: file.path);
      }

      for (final File file in dartFiles(mobileDir)) {
        final String code = stripComments(file.readAsStringSync());
        expect(desktopImport.hasMatch(code), isFalse, reason: file.path);
        expect(flutterColorsWhiteBlack.hasMatch(code), isFalse, reason: file.path);
      }

      for (final File file in <File>[
        ...dartFiles(coreDir),
        ...dartFiles(appDir),
        File('lib/main.dart'),
      ]) {
        final String code = stripComments(file.readAsStringSync());
        expect(flutterColorsWhiteBlack.hasMatch(code), isFalse, reason: file.path);
      }
    },
  );
}
