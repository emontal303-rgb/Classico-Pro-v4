import 'package:classico_pro/core/backup/legacy_v3_models.dart';
import 'package:classico_pro/core/backup/legacy_v3_money_utils.dart';

/// Unifies legacy `clientsDir` + `customers` + `archived_customers`, removes
/// repeated archived payments/debts, and emits balanced journal entries.
abstract final class LegacyV3CustomersTransform {
  static Map<String, Object?> build({
    required Map<String, Object?> legacy,
    required String tenantId,
    required String branchId,
    required String Function(Object? rawName) resolveUserId,
    required String nowIso,
    required List<String> warnings,
    required List<Map<String, Object?>> journalEntries,
    required List<Map<String, Object?>> journalLines,
    required String Function(String code) accountIdForCode,
  }) {
    final List<Object?> clientsDir = _asList(legacy['classico_clients_dir']);
    final List<Object?> activeCust = _asList(legacy['classico_customers']);
    final List<Object?> archCust =
        _asList(legacy['classico_archived_customers']);

    final Map<String, Map<String, Object?>> byLeg =
        <String, Map<String, Object?>>{};
    final Map<String, Map<String, Object?>> byName =
        <String, Map<String, Object?>>{};
    final List<Map<String, Object?>> customers = <Map<String, Object?>>[];
    final Set<String> seenLedger = <String>{};
    final Map<String, int> runningBal = <String, int>{};
    final List<Map<String, Object?>> ledger = <Map<String, Object?>>[];
    int dupPayments = 0;
    int dupDebts = 0;

    String normName(Object? s) =>
        (s ?? '').toString().trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

    Map<String, Object?>? ensureCust(
      Map<String, Object?> raw,
      bool archived, {
      bool matchByName = false,
    }) {
      final String legId =
          (raw['originalCustomerId'] ?? raw['id'] ?? raw['name'] ?? '')
              .toString()
              .trim();
      if (legId.isEmpty) return null;
      if (byLeg.containsKey(legId)) return byLeg[legId];
      final String nameKey = normName(raw['name']);
      if (matchByName && nameKey.isNotEmpty && byName.containsKey(nameKey)) {
        final Map<String, Object?> existing = byName[nameKey]!;
        byLeg[legId] = existing;
        return existing;
      }
      final String id = LegacyV3MoneyUtils.detUuid(tenantId, 'customer:$legId');
      final String ts = LegacyV3MoneyUtils.normalizeIsoUtc(
        raw['createdAt'] ?? raw['archivedAt'],
        nowIso,
      );
      final Map<String, Object?> row = <String, Object?>{
        'id': id, 'tenant_id': tenantId,
        'name': (raw['name'] ?? 'عميل').toString().trim(),
        'phone': raw['phone']?.toString().trim(),
        'credit_limit_piasters': 0, 'balance_piasters': 0,
        'is_archived': archived ? 1 : 0, 'notes': null, 'legacy_id': legId,
        'created_at': ts, 'updated_at': nowIso, 'deleted_at': null,
      };
      byLeg[legId] = row;
      if (nameKey.isNotEmpty && !byName.containsKey(nameKey)) {
        byName[nameKey] = row;
      }
      customers.add(row);
      return row;
    }

    for (final Map<String, Object?> m
        in activeCust.whereType<Map<String, Object?>>()) {
      final Map<String, Object?>? r = ensureCust(m, false);
      if (r != null) r['is_archived'] = 0;
    }
    for (final Map<String, Object?> m
        in clientsDir.whereType<Map<String, Object?>>()) {
      ensureCust(m, false, matchByName: true);
    }
    for (final Map<String, Object?> m
        in archCust.whereType<Map<String, Object?>>()) {
      ensureCust(m, true);
    }

    void process(Map<String, Object?> rawCust, bool fromArchived) {
      final String legCustId =
          (rawCust['originalCustomerId'] ?? rawCust['id'] ?? rawCust['name'] ?? '')
              .toString()
              .trim();
      final Map<String, Object?>? cust = byLeg[legCustId];
      if (cust == null) return;
      final String custId = cust['id']! as String;
      final List<Map<String, Object?>> entries = _asList(rawCust['ledger'])
          .whereType<Map<String, Object?>>()
          .toList()
        ..sort(
          (Map<String, Object?> a, Map<String, Object?> b) =>
              LegacyV3MoneyUtils.normalizeIsoUtc(a['timestamp'], nowIso)
                  .compareTo(
                    LegacyV3MoneyUtils.normalizeIsoUtc(b['timestamp'], nowIso),
                  ),
        );

      for (final Map<String, Object?> e in entries) {
        final String rawType =
            (e['type'] ?? 'debt').toString().toLowerCase().trim();
        final int rawAmt = LegacyV3MoneyUtils.egpToPiasters(e['amount']);
        if (rawAmt == 0) continue;
        final int absAmt = rawAmt.abs();
        final bool isPay = rawType == 'payment' ||
            rawType == 'pay' ||
            rawType == 'settlement' ||
            rawAmt < 0;
        final String postedAt =
            LegacyV3MoneyUtils.normalizeIsoUtc(e['timestamp'], nowIso);
        final String entryKey = e['id'] != null
            ? 'id:${e['id']}'
            : 'sig:$rawType:$postedAt:$absAmt';
        final String dedupeId = '$custId|$entryKey';
        final String dedupeSig =
            '$custId|sig:${isPay ? 'pay' : 'debt'}:$postedAt:$absAmt';
        if (seenLedger.contains(dedupeId) || seenLedger.contains(dedupeSig)) {
          if (fromArchived) {
            if (isPay) {
              dupPayments++;
            } else {
              dupDebts++;
            }
          }
          continue;
        }
        seenLedger.add(dedupeId);
        seenLedger.add(dedupeSig);

        final int signed = isPay ? -absAmt : absAmt;
        final int nextBal = (runningBal[custId] ?? 0) + signed;
        runningBal[custId] = nextBal;

        final String ledgerId = LegacyV3MoneyUtils.detUuid(
          tenantId, 'cust_ledger:$legCustId:$entryKey',
        );
        final String actorId = resolveUserId(e['processedBy'] ?? e['user']);
        ledger.add(<String, Object?>{
          'id': ledgerId, 'tenant_id': tenantId, 'branch_id': branchId,
          'customer_id': custId,
          'entry_type': isPay ? 'payment' : 'opening_balance',
          'amount_piasters': signed, 'running_balance_piasters': nextBal,
          'source_entity_type': 'legacy_customer_ledger',
          'source_entity_id': ledgerId, 'reversal_of_id': null,
          'processed_by_user_id': actorId,
          'description': (e['note'] ??
                  (isPay ? 'سداد نقدي (مرحل)' : 'رصيد آجل (مرحل)'))
              .toString()
              .trim(),
          'posted_at': postedAt, 'legacy_id': e['id']?.toString(),
          'created_at': postedAt, 'updated_at': nowIso,
        });

        final String jeId =
            LegacyV3MoneyUtils.detUuid(tenantId, 'je_cust:$ledgerId');
        journalEntries.add(<String, Object?>{
          'id': jeId, 'tenant_id': tenantId, 'branch_id': branchId,
          'entry_kind': isPay ? 'customer_payment' : 'opening_balance',
          'source_entity_type': 'customer_ledger', 'source_entity_id': ledgerId,
          'reversal_of_id': null, 'processed_by_user_id': actorId,
          'memo': 'ترحيل حركة عميل (${cust['name']})',
          'posted_at': postedAt, 'created_at': postedAt, 'updated_at': nowIso,
        });
        pushLegacyBalancedPair(
          tenantId: tenantId, jeId: jeId,
          debitAccountId: accountIdForCode(isPay ? '1010' : '1200'),
          creditAccountId: accountIdForCode(isPay ? '1200' : '3010'),
          amountPiasters: absAmt,
          debitMemo: isPay ? 'تحصيل آجل مرحّل' : 'رصيد مديونية افتتاحي',
          creditMemo: isPay ? 'تخفيض ذمم عميل' : 'مقابل أرصدة عملاء',
          postedAt: postedAt, nowIso: nowIso, journalLines: journalLines,
        );
      }
    }

    for (final Map<String, Object?> m
        in activeCust.whereType<Map<String, Object?>>()) {
      process(m, false);
    }
    for (final Map<String, Object?> m
        in archCust.whereType<Map<String, Object?>>()) {
      process(m, true);
    }
    for (final Map<String, Object?> c in customers) {
      c['balance_piasters'] = runningBal[c['id']! as String] ?? 0;
    }
    if (dupPayments > 0 || dupDebts > 0) {
      warnings.add(
        'تم إزالة $dupPayments دفعة مكررة و$dupDebts مديونية مكررة من أرشيف العملاء.',
      );
    }
    return <String, Object?>{
      'customers': customers,
      'customer_ledger': ledger,
      'dup_payments': dupPayments,
      'dup_debts': dupDebts,
    };
  }

  static List<Object?> _asList(Object? raw) =>
      raw is List<Object?> ? raw : const <Object?>[];
}
