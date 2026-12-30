import 'package:classico_pro/app/app_providers.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/gamepad/gamepad_controller.dart';
import 'package:classico_pro/core/gamepad/gamepad_models.dart';
import 'package:classico_pro/core/security/rbac_catalog.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/theme/app_theme_builder.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/presentation/desktop/gamepad_tester/desktop_gamepad_view.dart';
import 'package:classico_pro/presentation/desktop/tournaments/desktop_tournaments_dialog.dart';
import 'package:classico_pro/presentation/mobile/gamepad_tester/mobile_gamepad_view.dart';
import 'package:classico_pro/presentation/mobile/tournaments/mobile_tournaments_sheet.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestSession extends ActiveStaffSessionController {
  @override
  StaffSession? build() => StaffSession(
    userId: 'u1',
    tenantId: 't1',
    branchId: 'b1',
    username: 'admin',
    displayName: 'مدير',
    role: 'admin',
    isProtectedAdmin: true,
    businessName: 'Classico Test',
    permissions: RbacCatalog.allFull(),
  );
}

class _FakeGamepadNotifier extends GamepadControllerNotifier {
  @override
  GamepadLiveState build() => const GamepadLiveState(
    connected: true,
    controllerName: 'Mock DualSense',
    pollingHz: 120,
    maxLeftDrift: 0.04,
    maxRightDrift: 0.11,
  );
}

Widget _wrap(Widget child, ProviderContainer c, ThemeMode mode) {
  return UncontrolledProviderScope(
    container: c,
    child: MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const <Locale>[Locale('ar')],
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: buildAppTheme(
        tokens: AppTokens.light,
        controlRadius: 8,
        cardRadius: 10,
        minButtonHeight: 40,
        typographyScale: 1.0,
        visualDensity: VisualDensity.standard,
      ),
      darkTheme: buildAppTheme(
        tokens: AppTokens.dark,
        controlRadius: 8,
        cardRadius: 10,
        minButtonHeight: 40,
        typographyScale: 1.0,
        visualDensity: VisualDensity.standard,
      ),
      themeMode: mode,
      home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: child)),
    ),
  );
}

void main() {
  testWidgets('Desktop 1280x720 Dark/Light renders Tournaments & Gamepad with zero overflows', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final AppDatabase db = AppDatabase(NativeDatabase.memory());
    final ProviderContainer c = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        activeStaffSessionProvider.overrideWith(_TestSession.new),
        gamepadProvider.overrideWith(_FakeGamepadNotifier.new),
      ],
    );
    addTearDown(() async {
      c.dispose();
      await db.close();
    });

    await tester.pumpWidget(_wrap(const DesktopGamepadView(), c, ThemeMode.dark));
    await tester.pumpAndSettle();
    expect(find.text('Mock DualSense'), findsOneWidget);
    expect(find.text('120 Hz'), findsOneWidget);
    expect(tester.takeException(), isNull);

    c.read(themeModeProvider.notifier).setMode(ThemeMode.light);
    await tester.pumpWidget(_wrap(const DesktopTournamentsDialog(), c, ThemeMode.light));
    await tester.pumpAndSettle();
    expect(find.text('إدارة البطولات'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Mobile 360x780 renders Tournaments & Gamepad with zero overflows', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final AppDatabase db = AppDatabase(NativeDatabase.memory());
    final ProviderContainer c = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        activeStaffSessionProvider.overrideWith(_TestSession.new),
        gamepadProvider.overrideWith(_FakeGamepadNotifier.new),
      ],
    );
    addTearDown(() async {
      c.dispose();
      await db.close();
    });

    await tester.pumpWidget(_wrap(const MobileGamepadView(), c, ThemeMode.dark));
    await tester.pumpAndSettle();
    expect(find.text('Mock DualSense'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(_wrap(const MobileTournamentsSheet(), c, ThemeMode.light));
    await tester.pumpAndSettle();
    expect(find.text('البطولات'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
