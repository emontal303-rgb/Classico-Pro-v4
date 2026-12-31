import 'dart:async';

import 'package:classico_pro/core/accounting/accounting_exception.dart';
import 'package:classico_pro/core/accounting/business_clock.dart';
import 'package:classico_pro/core/accounting/ledger_account_codes.dart';
import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/operations/operations_providers.dart';
import 'package:classico_pro/core/printing/bw_pdf_builder.dart';
import 'package:classico_pro/core/printing/print_models.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/settings/reports_controller.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

class CustomersState {
  const CustomersState({
    this.isLoading = false,
    this.customers = const <CustomerRow>[],
    this.menuItems = const <MenuItemRow>[],
    this.staffNames = const <String, String>{},
    this.totalDebtPiasters = 0,
    this.collectedTodayPiasters = 0,
    this.errorMessage,
  });

  final bool isLoading;
  final List<CustomerRow> customers;
  final List<MenuItemRow> menuItems;
  final Map<String, String> staffNames;
  final int totalDebtPiasters;
  final int collectedTodayPiasters;
  final String? errorMessage;

  int get netRemainingPiasters => totalDebtPiasters;

  CustomersState copyWith({
    bool? isLoading,
    List<CustomerRow>? customers,
    List<MenuItemRow>? menuItems,
    Map<String, String>? staffNames,
    int? totalDebtPiasters,
    int? collectedTodayPiasters,
    String? errorMessage,
    bool clearError = false,
  }) {
    return CustomersState(
      isLoading: isLoading ?? this.isLoading,
      customers: customers ?? this.customers,
      menuItems: menuItems ?? this.menuItems,
      staffNames: staffNames ?? this.staffNames,
      totalDebtPiasters: totalDebtPiasters ?? this.totalDebtPiasters,
      collectedTodayPiasters:
          collectedTodayPiasters ?? this.collectedTodayPiasters,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Unified credit customers controller replacing legacy split
/// `clientsDir` + `customers`. Reads collected-today strictly from double-entry
/// `customer_payment` credits on account `1200` (zero double-counting!).
class CustomersController extends Notifier<CustomersState> {
  static const Uuid _uuid = Uuid();

  @override
  CustomersState build() => const CustomersState();

  AppDatabase get _db => ref.read(appDatabaseProvider);
  StaffSession? get _staff => ref.read(activeStaffSessionProvider);

  Future<void> refresh() async {
    final StaffSession? staff = _staff;
    if (staff == null) return;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final List<CustomerRow> list =
          await (_db.select(_db.customers)
                ..where(
                  ($CustomersTable t) =>
                      t.tenantId.equals(staff.tenantId) & t.deletedAt.isNull(),
                )
                ..orderBy(<OrderingTerm Function($CustomersTable)>[
                  ($CustomersTable t) => OrderingTerm.asc(t.isArchived),
                  ($CustomersTable t) => OrderingTerm.desc(t.balancePiasters),
                  ($CustomersTable t) => OrderingTerm.asc(t.name),
                ]))
              .get();
      final List<MenuItemRow> items =
          await (_db.select(_db.menuItems)
                ..where(
                  ($MenuItemsTable t) =>
                      t.tenantId.equals(staff.tenantId) &
                      t.deletedAt.isNull() &
                      t.isActive.equals(true),
                )
                ..orderBy(<OrderingTerm Function($MenuItemsTable)>[
                  ($MenuItemsTable t) => OrderingTerm.asc(t.name),
                ]))
              .get();
      final Map<String, String> staffNames = await loadStaffNameMap(
        _db,
        staff.tenantId,
      );

      final DateTime nowUtc = DateTime.now().toUtc();
      final int offsetHours = BusinessClock.cairoOffsetHours(nowUtc);
      final DateTime cairoNow = BusinessClock.toCairoWallTime(nowUtc);
      final DateTime startOfDayUtc = DateTime.utc(
        cairoNow.year,
        cairoNow.month,
        cairoNow.day,
      ).subtract(Duration(hours: offsetHours));
      final int collectedToday = await _db.accountingDao
          .sumCreditCollectionsPiasters(
            tenantId: staff.tenantId,
            arAccountCode: LedgerAccountCodes.customerReceivables,
            fromUtc: startOfDayUtc,
          );
      int totalDebt = 0;
      for (final CustomerRow c in list) {
        if (c.balancePiasters > 0) totalDebt += c.balancePiasters;
      }

      if (!ref.mounted) return;
      state = CustomersState(
        isLoading: false,
        customers: list,
        menuItems: items,
        staffNames: staffNames,
        totalDebtPiasters: totalDebt,
        collectedTodayPiasters: collectedToday < 0 ? 0 : collectedToday,
      );
    } on Exception catch (e) {
      if (ref.mounted) {
        state = state.copyWith(isLoading: false, errorMessage: '$e');
      }
    }
  }

  Future<void> saveCustomer({
    String? existingId,
    required String name,
    String? phone,
    int creditLimitPiasters = 0,
    String? notes,
  }) async {
    final StaffSession staff = _staff!;
    final String cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw const AccountingException('EMPTY_NAME', 'أدخل اسم العميل.');
    }
    if (creditLimitPiasters < 0) {
      throw const AccountingException(
        'INVALID_CREDIT_LIMIT',
        'الحد الائتماني لا يمكن أن يكون سالباً.',
      );
    }
    final DateTime nowUtc = DateTime.now().toUtc();
    if (existingId == null) {
      await _db.operationsDao.insertCustomer(
        CustomersCompanion.insert(
          id: _uuid.v4(),
          tenantId: staff.tenantId,
          name: cleanName,
          phone: Value<String?>(phone?.trim().isEmpty == true ? null : phone?.trim()),
          creditLimitPiasters: Value<int>(creditLimitPiasters),
          notes: Value<String?>(notes?.trim().isEmpty == true ? null : notes?.trim()),
          createdAt: Value<DateTime>(nowUtc),
          updatedAt: Value<DateTime>(nowUtc),
        ),
      );
    } else {
      await _db.operationsDao.updateCustomer(
        staff.tenantId,
        existingId,
        CustomersCompanion(
          name: Value<String>(cleanName),
          phone: Value<String?>(phone?.trim().isEmpty == true ? null : phone?.trim()),
          creditLimitPiasters: Value<int>(creditLimitPiasters),
          notes: Value<String?>(notes?.trim().isEmpty == true ? null : notes?.trim()),
          updatedAt: Value<DateTime>(nowUtc),
        ),
      );
    }
    await refresh();
  }

  Future<void> addOrderDebt({
    required String customerId,
    required String menuItemId,
    required int qty,
    bool overrideCreditLimit = false,
  }) async {
    final StaffSession staff = _staff!;
    await ref.read(customerAccountServiceProvider).addOrderDebtToCustomer(
      tenantId: staff.tenantId,
      branchId: staff.branchId.isEmpty ? null : staff.branchId,
      customerId: customerId,
      menuItemId: menuItemId,
      qty: qty,
      processedByUserId: staff.userId,
      overrideCreditLimit: overrideCreditLimit,
    );
    await refresh();
    unawaited(ref.read(reportsProvider.notifier).refreshIfLoaded());
  }

  Future<void> recordPayment({
    required String customerId,
    required int amountPiasters,
    required String method,
    String notes = '',
  }) async {
    final StaffSession staff = _staff!;
    await ref.read(customerAccountServiceProvider).recordCustomerPayment(
      tenantId: staff.tenantId,
      branchId: staff.branchId.isEmpty ? null : staff.branchId,
      customerId: customerId,
      amountPiasters: amountPiasters,
      method: method,
      processedByUserId: staff.userId,
      notes: notes,
    );
    await refresh();
    unawaited(ref.read(reportsProvider.notifier).refreshIfLoaded());
  }

  Future<void> archiveIfZero(String customerId) async {
    final StaffSession staff = _staff!;
    await ref.read(customerAccountServiceProvider).archiveCustomerIfZero(
      tenantId: staff.tenantId,
      customerId: customerId,
      processedByUserId: staff.userId,
    );
    await refresh();
  }

  Future<List<CustomerLedgerRow>> loadLedger(String customerId) async {
    final StaffSession? staff = _staff;
    if (staff == null) return const <CustomerLedgerRow>[];
    return _db.accountingDao.getCustomerLedgerHistory(
      staff.tenantId,
      customerId,
      limit: 200,
    );
  }

  Future<void> reversePaymentEntry({
    required CustomerLedgerRow entry,
    required String reason,
  }) async {
    final StaffSession staff = _staff!;
    if (!staff.isAdmin) {
      throw const AccountingException(
        'FORBIDDEN',
        'عكس القيود المالية متاح للمدير فقط.',
      );
    }
    if (entry.entryType == 'payment' && entry.sourceEntityId != null) {
      await ref.read(voucherReversalHelperProvider).voidCustomerPayment(
        tenantId: staff.tenantId,
        paymentJournalId: entry.sourceEntityId!,
        paymentLedgerId: entry.id,
        processedByUserId: staff.userId,
        reason: reason.trim().isEmpty ? 'عكس سداد عميل' : reason.trim(),
      );
    } else {
      await ref.read(reversalServiceProvider).reverseCustomerLedgerEntry(
        tenantId: staff.tenantId,
        originalLedgerId: entry.id,
        processedByUserId: staff.userId,
        reason: reason.trim().isEmpty ? 'عكس حركة دفتر عميل' : reason.trim(),
      );
    }
    await refresh();
    unawaited(ref.read(reportsProvider.notifier).refreshIfLoaded());
  }

  Future<CustomerStatementDocument> buildStatementDocument(
    CustomerRow customer,
  ) async {
    final StaffSession staff = _staff!;
    final List<CustomerLedgerRow> rows = await loadLedger(customer.id);
    final List<CustomerStatementLine> lines = rows
        .map(
          (CustomerLedgerRow r) => CustomerStatementLine(
            dateLabel: BwPdfBuilder.formatTimestamp(
              BusinessClock.toCairoWallTime(r.postedAt),
            ),
            description: r.description,
            entryTypeLabel: entryTypeLabelAr(r.entryType),
            amountPiasters: r.amountPiasters,
            runningBalancePiasters: r.runningBalancePiasters,
            processedByName: state.staffNames[r.processedByUserId] ?? 'غير معروف',
          ),
        )
        .toList(growable: false);
    return CustomerStatementDocument(
      businessName: staff.businessName,
      customerName: customer.name,
      customerPhone: customer.phone,
      generatedAtLocal: BusinessClock.toCairoWallTime(DateTime.now().toUtc()),
      currentBalancePiasters: customer.balancePiasters,
      creditLimitPiasters: customer.creditLimitPiasters,
      lines: lines,
    );
  }

  static String entryTypeLabelAr(String entryType) => switch (entryType) {
    'debt_session' => 'جلسة آجل',
    'debt_lounge' => 'صالة آجل',
    'debt_order' => 'طلب آجل',
    'payment' => 'سداد',
    'opening_balance' => 'رصيد افتتاحي',
    'reversal' => 'قيد عكسي',
    _ => entryType,
  };

  static String buildWhatsAppReminder({
    required String businessName,
    required CustomerRow customer,
  }) {
    final String amount = Money.fromPiasters(customer.balancePiasters).formatEgp();
    return 'مرحباً ${customer.name}، تذكير لطيف من $businessName بأن الرصيد '
        'المتبقي على حسابكم هو $amount. شكراً لتعاملكم معنا.';
  }
}

final NotifierProvider<CustomersController, CustomersState> customersProvider =
    NotifierProvider<CustomersController, CustomersState>(
      CustomersController.new,
    );
