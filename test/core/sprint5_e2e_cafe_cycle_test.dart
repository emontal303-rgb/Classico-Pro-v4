import 'package:classico_pro/core/accounting/ledger_account_codes.dart';
import 'package:classico_pro/core/accounting/scaled_qty.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/operations/auth_controller.dart';
import 'package:classico_pro/core/operations/customers_controller.dart';
import 'package:classico_pro/core/operations/expenses_controller.dart';
import 'package:classico_pro/core/operations/gaming_rooms_controller.dart';
import 'package:classico_pro/core/operations/inventory_bom_controller.dart';
import 'package:classico_pro/core/operations/lounge_pos_controller.dart';
import 'package:classico_pro/core/security/hardware_id_service.dart';
import 'package:classico_pro/core/security/license_service.dart';
import 'package:classico_pro/core/security/secure_kv_store.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/transfers/transfer_models.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('full Sprint 5 cafe cycle: goods expense -> recipe -> room -> order -> lounge transfer -> credit settle -> payment -> archive -> voidExpense', () async {
    final AppDatabase db = AppDatabase(NativeDatabase.memory());
    final ProviderContainer container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        secureKvStoreProvider.overrideWithValue(MemorySecureKvStore()),
        hardwareIdServiceProvider.overrideWithValue(
          HardwareIdService(rawEntropyOverride: () async => 'E2E-TEST-HW'),
        ),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await db.close();
    });

    await container.read(licenseProvider.notifier).initialize();
    await container.read(authProvider.notifier).completeFirstRunSetup(
      businessName: 'كلاسيكو E2E',
      adminDisplayName: 'المدير',
      username: 'admin',
      password: 'password123',
      pin: '1122',
    );
    final StaffSession staff = container.read(activeStaffSessionProvider)!;

    // 1. Add coffee beans ingredient + purchase via Expenses (`goods` link).
    final inv = container.read(inventoryBomProvider.notifier);
    await inv.saveIngredient(
      name: 'بن تركي',
      baseUnit: 'g',
      minThresholdScaled: ScaledQty.fromInt(200).scaled,
    );
    await inv.refresh();
    final RawIngredientRow coffeeIng = container.read(inventoryBomProvider).ingredients.first;

    final exp = container.read(expensesProvider.notifier);
    await exp.addExpense(
      category: 'goods',
      amountPiasters: 50000, // 500 ج for 1000g -> 0.50 ج/g
      notes: 'شراء بن',
      rawIngredientId: coffeeIng.id,
      inputQty: ScaledQty.fromInt(1),
      inputUnit: 'kg',
    );
    await inv.refresh();
    expect(
      container.read(inventoryBomProvider).ingredients.first.currentQty,
      ScaledQty.fromInt(1000).scaled,
    );

    // 2. Add menu item & 10g BOM recipe.
    await inv.saveMenuItem(
      name: 'قهوة تركي',
      salePricePiasters: 2500,
    );
    await inv.refresh();
    final MenuItemRow coffeeMenu = container.read(inventoryBomProvider).menuItems.first;
    await inv.saveRecipe(
      menuItemId: coffeeMenu.id,
      lines: <RecipeLineDraft>[
        RecipeLineDraft(
          rawIngredientId: coffeeIng.id,
          qtyBaseUnitsScaled: ScaledQty.fromInt(10).scaled,
        ),
      ],
    );
    expect(
      container.read(inventoryBomProvider).unitCostsPiasters[coffeeMenu.id],
      500, // 10g * 0.50 ج = 5.00 ج
    );

    // 3. Create unified credit customer.
    final cust = container.read(customersProvider.notifier);
    await cust.saveCustomer(
      name: 'كريم عميل',
      phone: '01099998888',
      creditLimitPiasters: 50000,
    );
    final CustomerRow customer = container.read(customersProvider).customers.first;

    // 4. Open PS5 room, add 2 coffees (20g), transfer full session to Lounge!
    final rooms = container.read(gamingRoomsProvider.notifier);
    await rooms.refresh();
    final GamingRoomVm ps1 = container.read(gamingRoomsProvider).rooms.first;
    await rooms.startSession(
      deviceId: ps1.device.id,
      pricingTypeId: ps1.device.pricingTypeId,
      hourlyRatePiasters: 6000,
      prepaidMinutes: 0,
    );
    final SessionRow running = container.read(gamingRoomsProvider).selectedRoom!.runningSession!;
    await rooms.addOrder(sessionId: running.id, menuItem: coffeeMenu, qty: 2);
    final TransferResult tr = await rooms.transferToLounge(
      sourceSessionId: running.id,
      newTableLabel: 'ترحيل PS1',
      mode: RoomToLoungeMode.fullSessionClose,
    );
    expect(tr.movedLineCount, greaterThanOrEqualTo(1));

    // 5. Settle Lounge invoice on credit -> deducts 20g BOM immediately!
    final lounge = container.read(loungePosProvider.notifier);
    await lounge.refresh();
    final LoungeInvoiceVm invVm = container.read(loungePosProvider).invoices.first;
    await lounge.settleInvoice(
      invoiceId: invVm.invoice.id,
      split: PaymentSplit.credit(invVm.totalPiasters),
      customerId: customer.id,
    );

    await inv.refresh();
    expect(
      container.read(inventoryBomProvider).ingredients.first.currentQty,
      ScaledQty.fromInt(980).scaled, // 1000g - 20g!
    );

    // 6. Pay full customer debt & verify zero double-counting + archiveIfZero!
    await cust.refresh();
    final int due = container.read(customersProvider).customers.first.balancePiasters;
    expect(due, greaterThanOrEqualTo(5000));
    await cust.recordPayment(
      customerId: customer.id,
      amountPiasters: due,
      method: 'cash',
      notes: 'سداد كامل',
    );
    await cust.refresh();
    expect(container.read(customersProvider).collectedTodayPiasters, due);
    expect(container.read(customersProvider).customers.first.balancePiasters, 0);
    await cust.archiveIfZero(customer.id);
    expect(container.read(customersProvider).customers.first.isArchived, isTrue);

    // 7. Void a standalone operating expense atomically & confirm balance == 0!
    await exp.addExpense(category: 'petty', amountPiasters: 3000, notes: 'مناديل');
    final ExpenseRow petty = container
        .read(expensesProvider)
        .expenses
        .firstWhere((e) => e.category == 'petty');
    await exp.voidExpense(expenseId: petty.id, reason: 'خطأ');
    expect(
      container.read(expensesProvider).expenses.firstWhere((e) => e.id == petty.id).isVoided,
      isTrue,
    );

    // 8. Global double-entry invariant: SUM(journal_lines.amount_piasters) == 0.
    final List<JournalLineRow> allLines = await db.select(db.journalLines).get();
    final int totalSum = allLines.fold<int>(0, (int s, JournalLineRow l) => s + l.amountPiasters);
    expect(totalSum, 0);

    // Verify operatingExpenses account netted back to 0 after void!
    final int opExpNet = await db.accountingDao.sumAccountPiasters(
      tenantId: staff.tenantId,
      accountCode: LedgerAccountCodes.operatingExpenses,
    );
    expect(opExpNet, 0);
  });
}
