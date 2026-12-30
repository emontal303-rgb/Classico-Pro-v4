import 'dart:io';

import 'package:classico_pro/app/app_providers.dart';
import 'package:classico_pro/app/app_shell_router.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/security/hardware_id_service.dart';
import 'package:classico_pro/core/security/license_service.dart';
import 'package:classico_pro/core/security/rbac_catalog.dart';
import 'package:classico_pro/core/security/secure_kv_store.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/ui_services/connectivity_service.dart';
import 'package:classico_pro/core/updates/update_controller.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _GoldenStaffNotifier extends ActiveStaffSessionController {
  _GoldenStaffNotifier(this._session);
  final StaffSession _session;

  @override
  StaffSession? build() => _session;
}

class _FixedThemeNotifier extends AppThemeModeController {
  _FixedThemeNotifier(this._mode);
  final ThemeMode _mode;

  @override
  ThemeMode build() => _mode;
}

class _FixedConnectivityNotifier extends ConnectivityController {
  @override
  ConnectionSnapshot build() => ConnectionSnapshot(
    kind: ConnectionStatusKind.online,
    lastCheckedAt: DateTime.utc(2026, 12, 29, 12, 0),
    transportLabel: 'Wi-Fi',
  );
}

Future<void> _loadFonts() async {
  final FontLoader cairo = FontLoader('Cairo');
  for (final String path in const <String>[
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Cairo-SemiBold.ttf',
    'assets/fonts/Cairo-Bold.ttf',
    'assets/fonts/Cairo-ExtraBold.ttf',
  ]) {
    final Uint8List bytes = File(path).readAsBytesSync();
    cairo.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
  }
  await cairo.load();

  for (final (String family, String asset) in const <(String, String)>[
    ('packages/phosphoricons_flutter/PhosphorRegular', 'packages/phosphoricons_flutter/lib/fonts/Phosphor.ttf'),
    ('packages/phosphoricons_flutter/PhosphorDuotone', 'packages/phosphoricons_flutter/lib/fonts/Phosphor-Duotone.ttf'),
    ('packages/phosphoricons_flutter/PhosphorFill', 'packages/phosphoricons_flutter/lib/fonts/Phosphor-Fill.ttf'),
  ]) {
    try {
      final ByteData data = await rootBundle.load(asset);
      final FontLoader loader = FontLoader(family)..addFont(Future<ByteData>.value(data));
      await loader.load();
    } on FlutterError {
      // Keep portable if package font path differs on another host.
    }
  }
}

Future<ProviderContainer> _makeGoldenContainer({
  required ThemeMode themeMode,
}) async {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  final AppDatabase db = AppDatabase(NativeDatabase.memory());
  final MemorySecureKvStore vault = MemorySecureKvStore();
  // Pin trial clock deterministically so goldens never drift across dates.
  final DateTime pinnedUtc = DateTime.utc(2026, 12, 29, 12, 0);
  final int fixedMs = pinnedUtc.millisecondsSinceEpoch;
  await vault.write('cp_trial_start_ms_v1', fixedMs.toString());
  await vault.write('cp_last_seen_clock_ms_v1', fixedMs.toString());

  final StaffSession admin = StaffSession(
    userId: 'u-golden',
    tenantId: 't-golden',
    branchId: 'b-golden',
    username: 'admin',
    displayName: 'مدير الصالة',
    role: 'admin',
    isProtectedAdmin: true,
    businessName: 'Classico Lounge',
    permissions: RbacCatalog.allFull(),
  );

  final ProviderContainer container = ProviderContainer(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      activeStaffSessionProvider.overrideWith(() => _GoldenStaffNotifier(admin)),
      themeModeProvider.overrideWith(() => _FixedThemeNotifier(themeMode)),
      connectivityProvider.overrideWith(_FixedConnectivityNotifier.new),
      // Pin app version so release bumps never drift golden snapshots.
      appVersionProvider.overrideWith((Ref ref) async => '0.1.0'),
      secureKvStoreProvider.overrideWithValue(vault),
      hardwareIdServiceProvider.overrideWithValue(
        HardwareIdService(rawEntropyOverride: () async => 'GOLDEN-TEST-HW'),
      ),
    ],
  );
  await container
      .read(licenseProvider.notifier)
      .initialize(nowOverrideUtc: pinnedUtc);
  return container;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _loadFonts();
  });

  for (final ThemeMode mode in const <ThemeMode>[ThemeMode.dark, ThemeMode.light]) {
    final String suffix = mode == ThemeMode.dark ? 'dark' : 'light';

    testWidgets(
      'Golden Desktop 1280x720 ($suffix)',
      tags: 'golden',
      (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final ProviderContainer container = await _makeGoldenContainer(themeMode: mode);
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

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/desktop_1280x720_$suffix.png'),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'Golden Mobile 390x844 ($suffix)',
      tags: 'golden',
      (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final ProviderContainer container = await _makeGoldenContainer(themeMode: mode);
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const AppShellRouter(isDesktopOverride: false),
        ),
      );
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/mobile_390x844_$suffix.png'),
      );
      expect(tester.takeException(), isNull);
    });
  }
}
