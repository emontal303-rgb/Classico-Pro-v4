import 'package:classico_pro/core/backup/legacy_v3_money_utils.dart';

/// Reconciliation summary returned after transforming/importing a legacy V3 JSON.
class LegacyV3ImportReport {
  const LegacyV3ImportReport({
    required this.ok,
    required this.devicesCount,
    required this.openSessionsCount,
    required this.closedSessionsCount,
    required this.menuCount,
    required this.loungeOpenCount,
    required this.loungeClosedCount,
    required this.customersCount,
    required this.customerNetBalancePiasters,
    required this.expensesCount,
    required this.expensesTotalPiasters,
    required this.salariesCount,
    required this.salariesTotalPiasters,
    required this.usersCount,
    required this.duplicatePaymentsRemoved,
    required this.duplicateDebtsRemoved,
    required this.duplicateExpensesRemoved,
    required this.warnings,
    required this.discrepancyPiasters,
  });

  final bool ok;
  final int devicesCount;
  final int openSessionsCount;
  final int closedSessionsCount;
  final int menuCount;
  final int loungeOpenCount;
  final int loungeClosedCount;
  final int customersCount;
  final int customerNetBalancePiasters;
  final int expensesCount;
  final int expensesTotalPiasters;
  final int salariesCount;
  final int salariesTotalPiasters;
  final int usersCount;
  final int duplicatePaymentsRemoved;
  final int duplicateDebtsRemoved;
  final int duplicateExpensesRemoved;
  final List<String> warnings;
  final int discrepancyPiasters;

  String toArabicSummary() {
    final String net =
        LegacyV3MoneyUtils.formatPiasters(customerNetBalancePiasters);
    final String exp = LegacyV3MoneyUtils.formatPiasters(expensesTotalPiasters);
    final String sal = LegacyV3MoneyUtils.formatPiasters(salariesTotalPiasters);
    final String diff = LegacyV3MoneyUtils.formatPiasters(discrepancyPiasters);
    return 'تم الاستيراد والمطابقة (فرق مالي: $diff ج)!\n'
        '• أجهزة: $devicesCount | جلسات مفتوحة: $openSessionsCount | مغلقة: $closedSessionsCount\n'
        '• قائمة أسعار: $menuCount | صالة مفتوحة: $loungeOpenCount | مغلقة: $loungeClosedCount\n'
        '• عملاء آجل: $customersCount (المتبقي: $net ج)\n'
        '• مصروفات: $expensesCount ($exp ج) | مرتبات: $salariesCount ($sal ج)\n'
        '• إزالة تكرارات: $duplicatePaymentsRemoved سداد + $duplicateDebtsRemoved دين + $duplicateExpensesRemoved مصروف';
  }
}

/// Shared helper to append balanced 2-line double-entry pairs.
void pushLegacyBalancedPair({
  required String tenantId,
  required String jeId,
  required String debitAccountId,
  required String creditAccountId,
  required int amountPiasters,
  required String debitMemo,
  required String creditMemo,
  required String postedAt,
  required String nowIso,
  required List<Map<String, Object?>> journalLines,
}) {
  journalLines.addAll(<Map<String, Object?>>[
    <String, Object?>{
      'id': LegacyV3MoneyUtils.detUuid(tenantId, 'jl:$jeId:dr'),
      'tenant_id': tenantId,
      'journal_entry_id': jeId,
      'account_id': debitAccountId,
      'amount_piasters': amountPiasters,
      'line_memo': debitMemo,
      'created_at': postedAt,
      'updated_at': nowIso,
    },
    <String, Object?>{
      'id': LegacyV3MoneyUtils.detUuid(tenantId, 'jl:$jeId:cr'),
      'tenant_id': tenantId,
      'journal_entry_id': jeId,
      'account_id': creditAccountId,
      'amount_piasters': -amountPiasters,
      'line_memo': creditMemo,
      'created_at': postedAt,
      'updated_at': nowIso,
    },
  ]);
}

/// Shared helper to convert legacy `orders` arrays into order-line maps.
int appendLegacyOrders({
  required List<Object?> rawOrders,
  required String tenantId,
  required String parentId,
  required String parentKey,
  required String idPrefix,
  required Map<String, String> menuIdByLegacy,
  required String actorId,
  required String createdAt,
  required String nowIso,
  required List<Map<String, Object?>> target,
  required String originKey,
}) {
  int sum = 0;
  int idx = 0;
  for (final Map<String, Object?> o
      in rawOrders.whereType<Map<String, Object?>>()) {
    final int qty = ((o['qty'] as num?)?.toInt() ?? 1).clamp(1, 10000);
    final int unitP = LegacyV3MoneyUtils.egpToPiasters(o['price']);
    final int lineP = o['total'] != null
        ? LegacyV3MoneyUtils.egpToPiasters(o['total'])
        : unitP * qty;
    sum += lineP;
    target.add(<String, Object?>{
      'id': LegacyV3MoneyUtils.detUuid(tenantId, '$idPrefix:$parentId:$idx'),
      'tenant_id': tenantId,
      parentKey: parentId,
      'menu_item_id':
          o['itemId'] != null ? menuIdByLegacy[o['itemId'].toString()] : null,
      'item_name_snapshot': (o['name'] ?? 'طلب').toString().trim(),
      'unit_price_piasters': unitP,
      'qty': qty,
      'total_piasters': lineP,
      'modifiers_json': '[]',
      originKey: null,
      'processed_by_user_id': actorId,
      'created_at': createdAt,
      'updated_at': nowIso,
      'deleted_at': null,
    });
    idx++;
  }
  return sum;
}
