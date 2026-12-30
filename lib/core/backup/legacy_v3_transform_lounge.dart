import 'package:classico_pro/core/backup/legacy_v3_models.dart';
import 'package:classico_pro/core/backup/legacy_v3_money_utils.dart';

/// Builds open & closed lounge invoices, item snapshots, and journal entries.
abstract final class LegacyV3LoungeTransform {
  static Map<String, List<Map<String, Object?>>> build({
    required Map<String, Object?> legacy,
    required String tenantId,
    required String branchId,
    required Map<String, String> menuIdByLegacy,
    required String defaultAdminUserId,
    required String Function(Object? rawName) resolveUserId,
    required String nowIso,
    required List<Map<String, Object?>> journalEntries,
    required List<Map<String, Object?>> journalLines,
    required String Function(String code) accountIdForCode,
  }) {
    final List<Map<String, Object?>> invoices = <Map<String, Object?>>[];
    final List<Map<String, Object?>> items = <Map<String, Object?>>[];

    final List<Map<String, Object?>> openRaw =
        _asList(legacy['classico_lounge_invoices'])
            .whereType<Map<String, Object?>>()
            .toList();
    for (int i = 0; i < openRaw.length; i++) {
      final Map<String, Object?> l = openRaw[i];
      final String legId = (l['id'] ?? 'lopen_$i').toString();
      final String id = LegacyV3MoneyUtils.detUuid(tenantId, 'lounge_open:$legId');
      final String startUtc =
          LegacyV3MoneyUtils.normalizeIsoUtc(l['startTime'], nowIso);
      final int sum = appendLegacyOrders(
        rawOrders: _asList(l['orders']),
        tenantId: tenantId, parentId: id, parentKey: 'lounge_invoice_id',
        idPrefix: 'litem_open', menuIdByLegacy: menuIdByLegacy,
        actorId: defaultAdminUserId, createdAt: startUtc, nowIso: nowIso,
        target: items, originKey: 'origin_session_id',
      );
      invoices.add(<String, Object?>{
        'id': id, 'tenant_id': tenantId, 'branch_id': branchId,
        'table_label': (l['name'] ?? 'فاتورة #${i + 1}').toString().trim(),
        'status': 'open', 'payment_status': 'open', 'total_piasters': sum,
        'paid_cash_piasters': 0, 'paid_digital_piasters': 0,
        'customer_id': null, 'origin_invoice_id': null,
        'origin_session_id': null, 'processed_by_user_id': defaultAdminUserId,
        'closed_at': null, 'notes': null, 'version': 1,
        'legacy_id': 'open:$legId', 'created_at': startUtc,
        'updated_at': nowIso, 'deleted_at': null,
      });
    }

    final List<Map<String, Object?>> histRaw =
        _asList(legacy['classico_lounge_history'])
            .whereType<Map<String, Object?>>()
            .toList();
    for (int i = 0; i < histRaw.length; i++) {
      final Map<String, Object?> l = histRaw[i];
      final String startUtc = LegacyV3MoneyUtils.normalizeIsoUtc(
        l['startTime'] ?? l['timestamp'], nowIso,
      );
      final String closedUtc = LegacyV3MoneyUtils.normalizeIsoUtc(
        l['endTime'] ?? l['timestamp'], startUtc,
      );
      final int total = LegacyV3MoneyUtils.egpToPiasters(l['total']);
      final String id = LegacyV3MoneyUtils.detUuid(
        tenantId, 'lounge_hist:$i:${l['name'] ?? ''}:$closedUtc:$total',
      );
      final String actorId = resolveUserId(l['processedBy']);
      appendLegacyOrders(
        rawOrders: _asList(l['orders']),
        tenantId: tenantId, parentId: id, parentKey: 'lounge_invoice_id',
        idPrefix: 'litem_hist', menuIdByLegacy: menuIdByLegacy,
        actorId: actorId, createdAt: closedUtc, nowIso: nowIso,
        target: items, originKey: 'origin_session_id',
      );
      final String rawPay = (l['paymentType'] ?? 'cash').toString().toLowerCase();
      final String payStatus = const <String>{
        'cash', 'instapay', 'wallet', 'split', 'credit',
      }.contains(rawPay)
          ? rawPay
          : 'cash';
      invoices.add(<String, Object?>{
        'id': id, 'tenant_id': tenantId, 'branch_id': branchId,
        'table_label': (l['name'] ?? 'فاتورة #${i + 1}').toString().trim(),
        'status': 'closed', 'payment_status': payStatus, 'total_piasters': total,
        'paid_cash_piasters': payStatus == 'cash' ? total : 0,
        'paid_digital_piasters':
            (payStatus == 'instapay' || payStatus == 'wallet') ? total : 0,
        'customer_id': null, 'origin_invoice_id': null,
        'origin_session_id': null, 'processed_by_user_id': actorId,
        'closed_at': closedUtc, 'notes': null, 'version': 1,
        'legacy_id': 'hist:$i', 'created_at': startUtc,
        'updated_at': nowIso, 'deleted_at': null,
      });
      if (total > 0) {
        final String jeId = LegacyV3MoneyUtils.detUuid(tenantId, 'je_lounge:$id');
        final String assetCode = payStatus == 'instapay'
            ? '1030'
            : payStatus == 'wallet'
                ? '1020'
                : payStatus == 'credit'
                    ? '1200'
                    : '1010';
        journalEntries.add(<String, Object?>{
          'id': jeId, 'tenant_id': tenantId, 'branch_id': branchId,
          'entry_kind': payStatus == 'credit' ? 'credit_sale' : 'lounge_sale',
          'source_entity_type': 'lounge_invoice', 'source_entity_id': id,
          'reversal_of_id': null, 'processed_by_user_id': actorId,
          'memo': 'فاتورة صالة مرحّلة',
          'posted_at': closedUtc, 'created_at': closedUtc, 'updated_at': nowIso,
        });
        pushLegacyBalancedPair(
          tenantId: tenantId, jeId: jeId,
          debitAccountId: accountIdForCode(assetCode),
          creditAccountId: accountIdForCode('4020'),
          amountPiasters: total,
          debitMemo: 'تحصيل فاتورة صالة مرحّلة',
          creditMemo: 'إيراد صالة مرحّل',
          postedAt: closedUtc, nowIso: nowIso, journalLines: journalLines,
        );
      }
    }

    return <String, List<Map<String, Object?>>>{
      'lounge_invoices': invoices,
      'lounge_invoice_items': items,
    };
  }

  static List<Object?> _asList(Object? raw) =>
      raw is List<Object?> ? raw : const <Object?>[];
}
