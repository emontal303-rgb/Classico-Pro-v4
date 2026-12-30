import 'dart:convert';

import 'package:classico_pro/core/accounting/accounting_exception.dart';
import 'package:classico_pro/core/accounting/ledger_account_codes.dart';
import 'package:classico_pro/core/accounting/posting_service.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/inventory/inventory_bom_service.dart';
import 'package:classico_pro/core/inventory/recipe_models.dart';
import 'package:classico_pro/core/transfers/sale_posting_helpers.dart';
import 'package:classico_pro/core/transfers/transfer_models.dart';
import 'package:drift/drift.dart';

/// Unified credit customer account operations fixing legacy audit bugs
/// (`FEATURE_AUDIT_V3 §12.ب #1–#7`) and Sprint 3 audit findings (`S3-H4, H5, M3`).
class CustomerAccountService {
  const CustomerAccountService({
    required this.db,
    required this.posting,
    required this.inventory,
  });

  final AppDatabase db;
  final PostingService posting;
  final InventoryBomService inventory;

  Future<CustomerDebtResult> addOrderDebtToCustomer({
    required String tenantId,
    String? branchId,
    required String customerId,
    required String menuItemId,
    required int qty,
    required String processedByUserId,
    List<RecipeModifier> modifiers = const <RecipeModifier>[],
    bool overrideCreditLimit = false,
    DateTime? nowUtc,
  }) async {
    SalePostingHelpers.requireActor(processedByUserId);
    if (qty <= 0) {
      throw const AccountingException(
        'INVALID_QTY',
        'الكمية يجب أن تكون أكبر من صفر.',
      );
    }
    final DateTime whenUtc = (nowUtc ?? DateTime.now()).toUtc();
    late CustomerDebtResult result;

    await db.transaction(() async {
      final MenuItemRow? item = await db.inventoryDao.getMenuItem(
        tenantId,
        menuItemId,
      );
      if (item == null || item.deletedAt != null) {
        throw const AccountingException('MENU_ITEM_NOT_FOUND', 'الصنف غير موجود.');
      }
      final int modExtra = modifiers.fold<int>(
        0,
        (int sum, RecipeModifier m) => sum + m.priceDeltaPiasters,
      );
      final int unitPrice = item.salePricePiasters + modExtra;
      if (unitPrice < 0) {
        throw const AccountingException(
          'INVALID_UNIT_PRICE',
          'سعر الوحدة بعد الإضافات لا يمكن أن يكون سالباً.',
        );
      }
      final int lineTotal = unitPrice * qty;

      await SalePostingHelpers.requireCreditCustomer(
        db: db,
        tenantId: tenantId,
        customerId: customerId,
        addDebtPiasters: lineTotal,
        overrideCreditLimit: overrideCreditLimit,
      );

      final String modifiersJson = jsonEncode(
        modifiers
            .map(
              (RecipeModifier m) => <String, dynamic>{
                'id': m.id,
                'name': m.name,
                if (m.rawIngredientId != null)
                  'raw_ingredient_id': m.rawIngredientId,
                'qty_delta_base': m.qtyDeltaBaseScaled / 10000,
                'exclude': m.excludeIngredient,
                'multiplier': m.multiplierScaled / 10000,
                'price_delta_piasters': m.priceDeltaPiasters,
              },
            )
            .toList(growable: false),
      );

      final String invId = posting.newId();
      await db.operationsDao.insertLoungeInvoice(
        LoungeInvoicesCompanion.insert(
          id: invId,
          tenantId: tenantId,
          branchId: Value<String?>(branchId),
          tableLabel: 'طلب عميل مباشر',
          status: const Value<String>('closed'),
          paymentStatus: const Value<String>('credit'),
          totalPiasters: Value<int>(lineTotal),
          customerId: Value<String?>(customerId),
          processedByUserId: Value<String?>(processedByUserId),
          closedAt: Value<DateTime>(whenUtc),
          createdAt: Value<DateTime>(whenUtc),
          updatedAt: Value<DateTime>(whenUtc),
        ),
      );
      await db.operationsDao.insertLoungeInvoiceItem(
        LoungeInvoiceItemsCompanion.insert(
          id: posting.newId(),
          tenantId: tenantId,
          loungeInvoiceId: invId,
          menuItemId: Value<String?>(item.id),
          itemNameSnapshot: item.name,
          unitPricePiasters: unitPrice,
          qty: qty,
          totalPiasters: lineTotal,
          modifiersJson: Value<String>(modifiersJson),
          processedByUserId: Value<String?>(processedByUserId),
          createdAt: Value<DateTime>(whenUtc),
          updatedAt: Value<DateTime>(whenUtc),
        ),
      );

      final StockDeductionResult stockRes = await inventory.deductOrderLines(
        tenantId: tenantId,
        branchId: branchId,
        lines: <OrderDeductionLine>[
          OrderDeductionLine(
            menuItemId: item.id,
            qty: qty,
            modifiers: modifiers,
          ),
        ],
        sourceEntityType: 'lounge_invoice',
        sourceEntityId: invId,
        processedByUserId: processedByUserId,
        occurredAtUtc: whenUtc,
      );

      final String journalId =
          (lineTotal > 0 || stockRes.totalCogsPiasters > 0)
          ? await posting.postEntry(
              tenantId: tenantId,
              branchId: branchId,
              entryKind: 'credit_sale',
              sourceEntityType: 'lounge_invoice',
              sourceEntityId: invId,
              processedByUserId: processedByUserId,
              memo: 'طلب آجل مباشر: ${item.name} ×$qty',
              postedAtUtc: whenUtc,
              loungeCountDelta: 1,
              lines: SalePostingHelpers.buildSaleJournalLines(
                split: PaymentSplit.credit(lineTotal),
                psRevenue: 0,
                cafeRevenue: lineTotal,
                cogs: stockRes.totalCogsPiasters,
              ),
            )
          : '';

      String ledgerId = '';
      int nextBal = (await db.operationsDao.getCustomer(
        tenantId,
        customerId,
      ))!.balancePiasters;
      if (lineTotal > 0) {
        final ({String ledgerId, int newBalancePiasters}) ledger = await posting
            .appendCustomerLedger(
              tenantId: tenantId,
              branchId: branchId,
              customerId: customerId,
              entryType: 'debt_order',
              amountPiasters: lineTotal,
              processedByUserId: processedByUserId,
              sourceEntityType: 'lounge_invoice',
              sourceEntityId: invId,
              description: '${item.name} ×$qty',
              postedAtUtc: whenUtc,
            );
        ledgerId = ledger.ledgerId;
        nextBal = ledger.newBalancePiasters;
      }

      await posting.writeAuditLog(
        tenantId: tenantId,
        branchId: branchId,
        actorUserId: processedByUserId,
        action: 'customer_order_debt_added',
        entityType: 'lounge_invoice',
        entityId: invId,
        summary: 'طلب آجل مباشر للعميل $customerId: ${item.name} ×$qty',
        createdAtUtc: whenUtc,
      );

      result = CustomerDebtResult(
        loungeInvoiceId: invId,
        journalEntryId: journalId,
        customerLedgerId: ledgerId,
        newBalancePiasters: nextBal,
        cogsPiasters: stockRes.totalCogsPiasters,
      );
    });
    return result;
  }

  Future<({String journalEntryId, String customerLedgerId, int newBalancePiasters})>
  recordCustomerPayment({
    required String tenantId,
    String? branchId,
    required String customerId,
    required int amountPiasters,
    required String method,
    required String processedByUserId,
    bool allowOverpayment = false,
    String notes = '',
    DateTime? nowUtc,
  }) async {
    SalePostingHelpers.requireActor(processedByUserId);
    if (amountPiasters <= 0) {
      throw const AccountingException(
        'INVALID_PAYMENT_AMOUNT',
        'مبلغ السداد يجب أن يكون أكبر من صفر.',
      );
    }
    final String assetCode = LedgerAccountCodes.assetAccountForPaymentMethod(
      method,
    );
    final String methodAr = LedgerAccountCodes.paymentMethodLabelAr(method);
    final DateTime whenUtc = (nowUtc ?? DateTime.now()).toUtc();
    late ({String journalEntryId, String customerLedgerId, int newBalancePiasters})
    result;

    await db.transaction(() async {
      final CustomerRow? customer = await db.operationsDao.getCustomer(
        tenantId,
        customerId,
      );
      if (customer == null || customer.deletedAt != null) {
        throw const AccountingException('CUSTOMER_NOT_FOUND', 'العميل غير موجود.');
      }
      if (!allowOverpayment && amountPiasters > customer.balancePiasters) {
        throw AccountingException(
          'OVERPAYMENT_NOT_ALLOWED',
          'مبلغ السداد ($amountPiasters) أكبر من الرصيد المستحق (${customer.balancePiasters}).',
        );
      }

      final String journalId = await posting.postEntry(
        tenantId: tenantId,
        branchId: branchId,
        entryKind: 'customer_payment',
        sourceEntityType: 'customer',
        sourceEntityId: customerId,
        processedByUserId: processedByUserId,
        memo: notes.isEmpty ? 'سداد مديونية عميل: ${customer.name}' : notes,
        postedAtUtc: whenUtc,
        lines: <JournalLineDraft>[
          JournalLineDraft(accountCode: assetCode, amountPiasters: amountPiasters),
          JournalLineDraft(
            accountCode: LedgerAccountCodes.customerReceivables,
            amountPiasters: -amountPiasters,
          ),
        ],
      );
      final ({String ledgerId, int newBalancePiasters}) ledger = await posting
          .appendCustomerLedger(
            tenantId: tenantId,
            branchId: branchId,
            customerId: customerId,
            entryType: 'payment',
            amountPiasters: -amountPiasters,
            processedByUserId: processedByUserId,
            sourceEntityType: 'journal_entry',
            sourceEntityId: journalId,
            description: notes.isEmpty ? 'سداد ($methodAr)' : notes,
            postedAtUtc: whenUtc,
          );

      await posting.writeAuditLog(
        tenantId: tenantId,
        branchId: branchId,
        actorUserId: processedByUserId,
        action: 'customer_payment_recorded',
        entityType: 'customer',
        entityId: customerId,
        summary: 'سداد $amountPiasters قرش ($methodAr) من العميل ${customer.name}',
        createdAtUtc: whenUtc,
      );

      result = (
        journalEntryId: journalId,
        customerLedgerId: ledger.ledgerId,
        newBalancePiasters: ledger.newBalancePiasters,
      );
    });
    return result;
  }

  Future<void> archiveCustomerIfZero({
    required String tenantId,
    required String customerId,
    required String processedByUserId,
  }) async {
    SalePostingHelpers.requireActor(processedByUserId);
    await db.transaction(() async {
      final CustomerRow? customer = await db.operationsDao.getCustomer(
        tenantId,
        customerId,
      );
      if (customer == null || customer.deletedAt != null) {
        throw const AccountingException('CUSTOMER_NOT_FOUND', 'العميل غير موجود.');
      }
      if (customer.isArchived) return;
      if (customer.balancePiasters != 0) {
        throw const AccountingException(
          'CUSTOMER_NON_ZERO_BALANCE',
          'لا يمكن أرشفة عميل لديه رصيد متبقٍ غير صفري.',
        );
      }
      await db.operationsDao.updateCustomer(
        tenantId,
        customerId,
        CustomersCompanion(
          isArchived: const Value<bool>(true),
          updatedAt: Value<DateTime>(DateTime.now().toUtc()),
        ),
      );
      await posting.writeAuditLog(
        tenantId: tenantId,
        actorUserId: processedByUserId,
        action: 'customer_archived',
        entityType: 'customer',
        entityId: customerId,
        summary: 'أرشفة العميل ${customer.name} بعد تصفير الرصيد',
      );
    });
  }
}
