import 'dart:convert';

import 'package:classico_pro/core/accounting/accounting_exception.dart';
import 'package:classico_pro/core/accounting/ledger_account_codes.dart';
import 'package:classico_pro/core/accounting/posting_service.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/inventory/recipe_models.dart';
import 'package:classico_pro/core/transfers/transfer_models.dart';

/// Shared guards, strict modifier/room-time parsing, and journal builders used
/// by both transfer and settlement engines (zero duplication).
abstract final class SalePostingHelpers {
  static void requireActor(String userId) {
    if (userId.trim().isEmpty) {
      throw const AccountingException(
        'MISSING_ACTOR',
        'يجب تحديد الموظف المسؤول عن العملية.',
      );
    }
  }

  static bool isRoomTimeMarker(String modifiersJson) {
    final Object? decoded;
    try {
      decoded = jsonDecode(modifiersJson);
    } on FormatException {
      throw const AccountingException(
        'CORRUPT_MODIFIERS_JSON',
        'تعذّر قراءة بيانات بند الفاتورة (تالف).',
      );
    }
    if (decoded is List) {
      return decoded.any((Object? e) => e is Map && e['type'] == 'room_time');
    }
    return false;
  }

  static List<RecipeModifier> parseModifiers(String rawJson) {
    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } on FormatException {
      throw const AccountingException(
        'CORRUPT_MODIFIERS_JSON',
        'تعذّر قراءة إضافات الصنف (JSON تالف).',
      );
    }
    if (decoded is List) {
      return decoded
          .whereType<Map<String, dynamic>>()
          .where((Map<String, dynamic> m) => m['type'] != 'room_time')
          .map(RecipeModifier.fromJson)
          .toList(growable: false);
    }
    return const <RecipeModifier>[];
  }

  static Future<CustomerRow> requireCreditCustomer({
    required AppDatabase db,
    required String tenantId,
    required String? customerId,
    required int addDebtPiasters,
    required bool overrideCreditLimit,
  }) async {
    if (customerId == null || customerId.trim().isEmpty) {
      throw const AccountingException(
        'CUSTOMER_REQUIRED',
        'يجب اختيار عميل لترحيل المبلغ الآجل.',
      );
    }
    final CustomerRow? customer = await db.operationsDao.getCustomer(
      tenantId,
      customerId,
    );
    if (customer == null || customer.deletedAt != null || customer.isArchived) {
      throw const AccountingException(
        'CUSTOMER_UNAVAILABLE',
        'العميل غير متاح أو مؤرشف.',
      );
    }
    if (!overrideCreditLimit &&
        customer.creditLimitPiasters > 0 &&
        customer.balancePiasters + addDebtPiasters >
            customer.creditLimitPiasters) {
      throw const AccountingException(
        'CREDIT_LIMIT_EXCEEDED',
        'تم تجاوز الحد الائتماني المسموح للعميل.',
      );
    }
    return customer;
  }

  static List<JournalLineDraft> buildSaleJournalLines({
    required PaymentSplit split,
    required int psRevenue,
    required int cafeRevenue,
    required int cogs,
  }) {
    return <JournalLineDraft>[
      if (split.cashPiasters > 0)
        JournalLineDraft(
          accountCode: LedgerAccountCodes.cashDrawer,
          amountPiasters: split.cashPiasters,
        ),
      if (split.instapayPiasters > 0)
        JournalLineDraft(
          accountCode: LedgerAccountCodes.instapay,
          amountPiasters: split.instapayPiasters,
        ),
      if (split.walletPiasters > 0)
        JournalLineDraft(
          accountCode: LedgerAccountCodes.vodafoneCash,
          amountPiasters: split.walletPiasters,
        ),
      if (split.creditPiasters > 0)
        JournalLineDraft(
          accountCode: LedgerAccountCodes.customerReceivables,
          amountPiasters: split.creditPiasters,
        ),
      if (psRevenue > 0)
        JournalLineDraft(
          accountCode: LedgerAccountCodes.psRevenue,
          amountPiasters: -psRevenue,
        ),
      if (cafeRevenue > 0)
        JournalLineDraft(
          accountCode: LedgerAccountCodes.cafeRevenue,
          amountPiasters: -cafeRevenue,
        ),
      if (cogs > 0) ...<JournalLineDraft>[
        JournalLineDraft(
          accountCode: LedgerAccountCodes.cogs,
          amountPiasters: cogs,
        ),
        JournalLineDraft(
          accountCode: LedgerAccountCodes.rawInventory,
          amountPiasters: -cogs,
        ),
      ],
    ];
  }
}
