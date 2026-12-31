import 'package:classico_pro/core/accounting/accounting_exception.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/inventory/stock_check_service.dart';
import 'package:classico_pro/core/operations/lounge_pos_models.dart';
import 'package:classico_pro/core/operations/operations_providers.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/transfers/transfer_models.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

export 'package:classico_pro/core/operations/lounge_pos_models.dart';

/// Shared Riverpod v3 controller for Lounge POS.
class LoungePosController extends Notifier<LoungePosState> {
  static const Uuid _uuid = Uuid();

  @override
  LoungePosState build() => const LoungePosState();

  AppDatabase get _db => ref.read(appDatabaseProvider);
  StaffSession? get _staff => ref.read(activeStaffSessionProvider);

  void selectInvoice(String invoiceId) {
    state = state.copyWith(selectedInvoiceId: invoiceId, clearError: true);
  }

  Future<void> refresh() async {
    final StaffSession? staff = _staff;
    if (staff == null) return;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final List<LoungeInvoiceRow> openRows =
          await (_db.select(_db.loungeInvoices)
                ..where(
                  ($LoungeInvoicesTable t) =>
                      t.tenantId.equals(staff.tenantId) &
                      t.status.equals('open') &
                      t.deletedAt.isNull(),
                )
                ..orderBy(<OrderingTerm Function($LoungeInvoicesTable)>[
                  ($LoungeInvoicesTable t) => OrderingTerm.asc(t.createdAt),
                ]))
              .get();
      final List<LoungeInvoiceVm> vms = <LoungeInvoiceVm>[];
      for (final LoungeInvoiceRow row in openRows) {
        final List<LoungeInvoiceItemRow> items = await _db.operationsDao
            .listLoungeInvoiceItems(staff.tenantId, row.id);
        vms.add(LoungeInvoiceVm(invoice: row, items: items));
      }

      final List<MenuItemRow> menuItems =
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
      final List<SessionRow> running =
          await (_db.select(_db.sessions)
                ..where(
                  ($SessionsTable t) =>
                      t.tenantId.equals(staff.tenantId) &
                      t.status.equals('running') &
                      t.deletedAt.isNull(),
                )
                ..orderBy(<OrderingTerm Function($SessionsTable)>[
                  ($SessionsTable t) => OrderingTerm.asc(t.gamingDeviceName),
                ]))
              .get();
      final List<CustomerRow> customers =
          await (_db.select(_db.customers)
                ..where(
                  ($CustomersTable t) =>
                      t.tenantId.equals(staff.tenantId) &
                      t.deletedAt.isNull() &
                      t.isArchived.equals(false),
                )
                ..orderBy(<OrderingTerm Function($CustomersTable)>[
                  ($CustomersTable t) => OrderingTerm.asc(t.name),
                ]))
              .get();
      final List<LoungeInvoiceRow> recent =
          await (_db.select(_db.loungeInvoices)
                ..where(
                  ($LoungeInvoicesTable t) =>
                      t.tenantId.equals(staff.tenantId) & t.deletedAt.isNull(),
                )
                ..orderBy(<OrderingTerm Function($LoungeInvoicesTable)>[
                  ($LoungeInvoicesTable t) => OrderingTerm.desc(t.createdAt),
                ])
                ..limit(60))
              .get();
      final Set<String> labels = <String>{
        for (final LoungeInvoiceRow r in recent)
          if (r.tableLabel.trim().isNotEmpty &&
              r.tableLabel.trim() != 'طلب عميل مباشر')
            r.tableLabel.trim(),
      };

      if (!ref.mounted) return;
      final String? nextSel =
          vms.any((LoungeInvoiceVm v) => v.invoice.id == state.selectedInvoiceId)
          ? state.selectedInvoiceId
          : (vms.isNotEmpty ? vms.first.invoice.id : null);
      state = LoungePosState(
        isLoading: false,
        invoices: vms,
        selectedInvoiceId: nextSel,
        menuItems: menuItems,
        runningSessions: running,
        customers: customers,
        pastLabels: labels.toList(growable: false),
      );
    } on Exception catch (e) {
      if (ref.mounted) {
        state = state.copyWith(isLoading: false, errorMessage: '$e');
      }
    }
  }

  String suggestNextLabel() {
    int maxNum = 100;
    final RegExp numPattern = RegExp(r'#(\d+)');
    for (final String label in <String>[
      ...state.pastLabels,
      ...state.invoices.map((LoungeInvoiceVm v) => v.invoice.tableLabel),
    ]) {
      final RegExpMatch? m = numPattern.firstMatch(label);
      if (m != null) {
        final int? parsed = int.tryParse(m.group(1)!);
        if (parsed != null && parsed > maxNum) maxNum = parsed;
      }
    }
    return 'فاتورة #${maxNum + 1}';
  }

  Future<String> openInvoice({String? tableLabel}) async {
    final StaffSession staff = _staff!;
    final String label = (tableLabel == null || tableLabel.trim().isEmpty)
        ? suggestNextLabel()
        : tableLabel.trim();
    final DateTime nowUtc = DateTime.now().toUtc();
    final String id = _uuid.v4();
    await _db.operationsDao.insertLoungeInvoice(
      LoungeInvoicesCompanion.insert(
        id: id,
        tenantId: staff.tenantId,
        branchId: Value<String?>(staff.branchId.isEmpty ? null : staff.branchId),
        tableLabel: label,
        processedByUserId: Value<String?>(staff.userId),
        createdAt: Value<DateTime>(nowUtc),
        updatedAt: Value<DateTime>(nowUtc),
      ),
    );
    await refresh();
    selectInvoice(id);
    return id;
  }

  Future<void> addItem({
    required String invoiceId,
    required MenuItemRow menuItem,
    required int qty,
  }) async {
    final StaffSession? staff = _staff;
    if (staff == null || qty <= 0) return;
    final StockWarningReport warning = await StockCheckService.checkOrderItem(
      db: _db,
      tenantId: staff.tenantId,
      menuItem: menuItem,
      qty: qty,
    );
    final DateTime nowUtc = DateTime.now().toUtc();
    await _db.transaction(() async {
      final LoungeInvoiceRow? inv = await _db.operationsDao.getLoungeInvoice(
        staff.tenantId,
        invoiceId,
      );
      if (inv == null || inv.status != 'open' || inv.deletedAt != null) {
        throw const AccountingException(
          'INVOICE_NOT_OPEN',
          'لا يمكن إضافة أصناف لفاتورة مغلقة أو مرحّلة.',
        );
      }
      await _db.operationsDao.insertLoungeInvoiceItem(
        LoungeInvoiceItemsCompanion.insert(
          id: _uuid.v4(),
          tenantId: staff.tenantId,
          loungeInvoiceId: invoiceId,
          menuItemId: Value<String?>(menuItem.id),
          itemNameSnapshot: menuItem.name,
          unitPricePiasters: menuItem.salePricePiasters,
          qty: qty,
          totalPiasters: menuItem.salePricePiasters * qty,
          processedByUserId: Value<String?>(staff.userId),
          createdAt: Value<DateTime>(nowUtc),
          updatedAt: Value<DateTime>(nowUtc),
        ),
      );
      final int total = await _db.operationsDao.recomputeLoungeInvoiceTotal(
        staff.tenantId,
        invoiceId,
      );
      await _db.operationsDao.updateLoungeInvoice(
        staff.tenantId,
        invoiceId,
        LoungeInvoicesCompanion(
          totalPiasters: Value<int>(total),
          updatedAt: Value<DateTime>(nowUtc),
        ),
      );
    });
    if (warning.hasWarning && ref.mounted) {
      ref.read(toastProvider.notifier).warning(
        warning.toArabicMessage(),
        title: 'تنبيه مخزون',
      );
    }
    await refresh();
  }

  Future<void> removeItem({
    required String invoiceId,
    required String itemId,
  }) async {
    final StaffSession? staff = _staff;
    if (staff == null) return;
    final DateTime nowUtc = DateTime.now().toUtc();
    await _db.transaction(() async {
      await _db.operationsDao.softDeleteLoungeInvoiceItem(
        staff.tenantId,
        itemId,
        nowUtc,
      );
      final int total = await _db.operationsDao.recomputeLoungeInvoiceTotal(
        staff.tenantId,
        invoiceId,
      );
      await _db.operationsDao.updateLoungeInvoice(
        staff.tenantId,
        invoiceId,
        LoungeInvoicesCompanion(
          totalPiasters: Value<int>(total),
          updatedAt: Value<DateTime>(nowUtc),
        ),
      );
    });
    await refresh();
  }

  Future<void> deleteOpenInvoice(String invoiceId) async {
    final StaffSession? staff = _staff;
    if (staff == null) return;
    final LoungeInvoiceRow? inv = await _db.operationsDao.getLoungeInvoice(
      staff.tenantId,
      invoiceId,
    );
    if (inv == null || inv.status != 'open') {
      throw const AccountingException(
        'CANNOT_DELETE_INVOICE',
        'لا يمكن حذف فاتورة مغلقة أو مرحّلة.',
      );
    }
    final DateTime nowUtc = DateTime.now().toUtc();
    await _db.transaction(() async {
      await (_db.update(_db.loungeInvoiceItems)
            ..where(
              ($LoungeInvoiceItemsTable t) =>
                  t.tenantId.equals(staff.tenantId) &
                  t.loungeInvoiceId.equals(invoiceId) &
                  t.deletedAt.isNull(),
            ))
          .write(
        LoungeInvoiceItemsCompanion(
          deletedAt: Value<DateTime>(nowUtc),
          updatedAt: Value<DateTime>(nowUtc),
        ),
      );
      await _db.operationsDao.updateLoungeInvoice(
        staff.tenantId,
        invoiceId,
        LoungeInvoicesCompanion(
          deletedAt: Value<DateTime>(nowUtc),
          updatedAt: Value<DateTime>(nowUtc),
        ),
      );
      await ref.read(postingServiceProvider).writeAuditLog(
        tenantId: staff.tenantId,
        branchId: staff.branchId.isEmpty ? null : staff.branchId,
        actorUserId: staff.userId,
        action: 'lounge_invoice_deleted',
        severity: 'warning',
        entityType: 'lounge_invoice',
        entityId: invoiceId,
        summary: 'حذف فاتورة صالة مفتوحة: ${inv.tableLabel} (${inv.totalPiasters} قرش)',
        createdAtUtc: nowUtc,
      );
    });
    await refresh();
  }

  Future<SettlementResult> settleInvoice({
    required String invoiceId,
    required PaymentSplit split,
    String? customerId,
    bool overrideCreditLimit = false,
  }) async {
    final StaffSession staff = _staff!;
    final SettlementResult res = await ref
        .read(invoiceSettlementServiceProvider)
        .settleLoungeInvoice(
          tenantId: staff.tenantId,
          loungeInvoiceId: invoiceId,
          split: split,
          processedByUserId: staff.userId,
          customerId: customerId,
          overrideCreditLimit: overrideCreditLimit,
        );
    await refresh();
    return res;
  }

  Future<TransferResult> transferToRoom({
    required String invoiceId,
    required String targetSessionId,
  }) async {
    final StaffSession staff = _staff!;
    final TransferResult res = await ref
        .read(invoiceTransferServiceProvider)
        .transferLoungeToSession(
          tenantId: staff.tenantId,
          sourceLoungeInvoiceId: invoiceId,
          targetSessionId: targetSessionId,
          processedByUserId: staff.userId,
        );
    await refresh();
    return res;
  }

  Future<TransferResult> transferToCustomer({
    required String invoiceId,
    required String customerId,
    bool overrideCreditLimit = false,
  }) async {
    final StaffSession staff = _staff!;
    final TransferResult res = await ref
        .read(invoiceTransferServiceProvider)
        .transferLoungeToCustomer(
          tenantId: staff.tenantId,
          loungeInvoiceId: invoiceId,
          customerId: customerId,
          processedByUserId: staff.userId,
          overrideCreditLimit: overrideCreditLimit,
        );
    await refresh();
    return res;
  }
}

final NotifierProvider<LoungePosController, LoungePosState> loungePosProvider =
    NotifierProvider<LoungePosController, LoungePosState>(
      LoungePosController.new,
    );
