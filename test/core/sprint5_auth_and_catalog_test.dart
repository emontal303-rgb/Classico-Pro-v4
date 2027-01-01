import 'package:classico_pro/core/catalog/expense_category_catalog.dart';
import 'package:classico_pro/core/catalog/menu_category_catalog.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/operations/auth_controller.dart';
import 'package:classico_pro/core/security/access_control_service.dart';
import 'package:classico_pro/core/security/hardware_id_service.dart';
import 'package:classico_pro/core/security/license_service.dart';
import 'package:classico_pro/core/security/secure_kv_store.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('catalogs expose exact 15 smart menu categories and 10 expense UI categories (9 DB)', () {
    expect(MenuCategoryCatalog.categories.length, 15);
    expect(MenuCategoryCatalog.inferKeyFromName('قهوة تركي محوج'), 'coffee');
    expect(MenuCategoryCatalog.inferKeyFromName('بيبسي كانز'), 'cans');
    expect(MenuCategoryCatalog.inferKeyFromName('وافل نوتيلا'), 'waffle');
    expect(MenuCategoryCatalog.inferKeyFromName('إندومي فراخ'), 'indomie');
    expect(MenuCategoryCatalog.inferKeyFromName('شيشة تفاحتين'), 'shisha');
    expect(MenuCategoryCatalog.inferKeyFromName('موهيتو توت'), 'mojito');
    expect(MenuCategoryCatalog.inferKeyFromName('مياه معدنية'), 'water');
    expect(MenuCategoryCatalog.inferKeyFromName('صنف غامض'), 'other');

    expect(
      ExpenseCategoryCatalog.categories.map((c) => c.key).toList(),
      const <String>[
        'goods',
        'electricity',
        'gas',
        'water',
        'internet',
        'rent',
        'spare_parts',
        'maintenance',
        'petty',
        'other',
      ],
    );
    expect(
      ExpenseCategoryCatalog.categories.map((c) => c.storageCategory).toSet(),
      const <String>{
        'goods',
        'electricity',
        'gas',
        'water',
        'rent',
        'spare_parts',
        'maintenance',
        'petty',
        'other',
      },
    );
    expect(
      ExpenseCategoryCatalog.resolveForExpense('other', '[إنترنت] فاتورة').key,
      'internet',
    );
    expect(ExpenseCategoryCatalog.displayNotes('[إنترنت] فاتورة'), 'فاتورة');
  });

  test('First-Run setup, PBKDF2 login, Quick PIN switch, and fail-closed logout', () async {
    final AppDatabase db = AppDatabase(NativeDatabase.memory());
    final ProviderContainer container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        secureKvStoreProvider.overrideWithValue(MemorySecureKvStore()),
        hardwareIdServiceProvider.overrideWithValue(
          HardwareIdService(rawEntropyOverride: () async => 'AUTH-TEST-HW'),
        ),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await db.close();
    });

    await container.read(licenseProvider.notifier).initialize();
    await container.read(authProvider.notifier).hydrate();
    expect(container.read(authProvider).needsSetup, isTrue);
    // Fail-closed before login!
    expect(container.read(activeStaffSessionProvider), isNull);
    expect(container.read(accessControlProvider).canEdit('monitoring'), isFalse);

    final bool setupOk = await container
        .read(authProvider.notifier)
        .completeFirstRunSetup(
          businessName: 'كلاسيكو لاونج',
          adminDisplayName: 'أيمن المدير',
          username: 'admin',
          password: 'strongPassword123',
          pin: '2468',
        );
    expect(setupOk, isTrue);
    expect(container.read(activeStaffSessionProvider)?.isAdmin, isTrue);
    expect(container.read(accessControlProvider).canEdit('monitoring'), isTrue);

    // Starter rooms & pricing types were seeded.
    final List<GamingDeviceRow> devices = await db.select(db.gamingDevices).get();
    final List<DevicePricingTypeRow> types = await db.select(db.devicePricingTypes).get();
    expect(devices.length, 6);
    expect(types.length, 6);

    // Logout must fail closed.
    container.read(authProvider.notifier).logout();
    expect(container.read(activeStaffSessionProvider), isNull);
    expect(container.read(accessControlProvider).canView('monitoring'), isFalse);

    // Wrong password rejected.
    final bool badLogin = await container
        .read(authProvider.notifier)
        .loginWithPassword(username: 'admin', password: 'wrong');
    expect(badLogin, isFalse);
    expect(container.read(activeStaffSessionProvider), isNull);

    // Valid password succeeds.
    final bool goodLogin = await container
        .read(authProvider.notifier)
        .loginWithPassword(username: 'admin', password: 'strongPassword123');
    expect(goodLogin, isTrue);
    expect(container.read(activeStaffSessionProvider)?.username, 'admin');

    // Quick PIN switch works too.
    container.read(authProvider.notifier).logout();
    final bool badPin = await container.read(authProvider.notifier).switchWithPin('0000');
    expect(badPin, isFalse);
    final bool goodPin = await container.read(authProvider.notifier).switchWithPin('2468');
    expect(goodPin, isTrue);
    expect(container.read(activeStaffSessionProvider)?.effectiveName, 'أيمن المدير');
  });
}
