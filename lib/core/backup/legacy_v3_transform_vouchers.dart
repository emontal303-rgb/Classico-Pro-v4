import 'package:classico_pro/core/accounting/business_clock.dart';
import 'package:classico_pro/core/backup/legacy_v3_models.dart';
import 'package:classico_pro/core/backup/legacy_v3_money_utils.dart';

/// Builds expenses (deduped), salary records, audit logs, and daily summaries.
abstract final class LegacyV3VoucherTransform {
  static Map<String, Object?> buildVouchers({
    required Map<String, Object?> legacy,
    required String tenantId,
    required String branchId,
    required String Function(Object? rawName) resolveUserId,
    required String Function(Object? rawName) resolveEmployeeUserId,
    required String nowIso,
    required List<String> warnings,
    required List<Map<String, Object?>> journalEntries,
    required List<Map<String, Object?>> journalLines,
    required String Function(String code) accountIdForCode,
  }) {
    final List<Map<String, Object?>> expRaw = <Map<String, Object?>>[
      ..._asList(legacy['classico_expenses']).whereType<Map<String, Object?>>(),
      ..._asList(legacy['classico_archived_expenses'])
          .whereType<Map<String, Object?>>(),
    ];
    final Set<String> seenExp = <String>{};
    final List<Map<String, Object?>> expenses = <Map<String, Object?>>[];
    int dupExpenses = 0;

    for (int i = 0; i < expRaw.length; i++) {
      final Map<String, Object?> e = expRaw[i];
      final int amt = LegacyV3MoneyUtils.egpToPiasters(e['amount']);
      if (amt <= 0) continue;
      final String legId =
          (e['id'] ?? 'exp_${i}_${e['timestamp'] ?? ''}').toString();
      if (!seenExp.add(legId)) {
        dupExpenses++;
        continue;
      }
      final String id = LegacyV3MoneyUtils.detUuid(tenantId, 'expense:$legId');
      final String occurredAt =
          LegacyV3MoneyUtils.normalizeIsoUtc(e['timestamp'], nowIso);
      final String actorId = resolveUserId(e['processedBy'] ?? e['user']);
      expenses.add(<String, Object?>{
        'id': id, 'tenant_id': tenantId, 'branch_id': branchId,
        'category': LegacyV3MoneyUtils.normalizeExpenseCategory(e['category']),
        'amount_piasters': amt, 'raw_ingredient_id': null,
        'purchase_qty_base': null, 'processed_by_user_id': actorId,
        'notes': (e['note'] ?? e['reason'] ?? '').toString().trim(),
        'is_voided': 0, 'reversal_entry_id': null, 'occurred_at': occurredAt,
        'legacy_id': legId, 'created_at': occurredAt,
        'updated_at': nowIso, 'deleted_at': null,
      });
      final String jeId = LegacyV3MoneyUtils.detUuid(tenantId, 'je_exp:$id');
      journalEntries.add(<String, Object?>{
        'id': jeId, 'tenant_id': tenantId, 'branch_id': branchId,
        'entry_kind': 'expense', 'source_entity_type': 'expense',
        'source_entity_id': id, 'reversal_of_id': null,
        'processed_by_user_id': actorId, 'memo': 'مصروف مرحّل',
        'posted_at': occurredAt, 'created_at': occurredAt, 'updated_at': nowIso,
      });
      pushLegacyBalancedPair(
        tenantId: tenantId, jeId: jeId,
        debitAccountId: accountIdForCode('5030'),
        creditAccountId: accountIdForCode('1010'),
        amountPiasters: amt, debitMemo: 'مصروف تشغيلي مرحّل',
        creditMemo: 'صرف من الصندوق مرحّل',
        postedAt: occurredAt, nowIso: nowIso, journalLines: journalLines,
      );
    }
    if (dupExpenses > 0) {
      warnings.add('تم إزالة $dupExpenses مصروف مكرر بين السجل المفتوح والأرشيف.');
    }

    final List<Map<String, Object?>> salRaw =
        _asList(legacy['classico_archived_salaries'])
            .whereType<Map<String, Object?>>()
            .toList();
    final List<Map<String, Object?>> salaryRecords = <Map<String, Object?>>[];
    for (int i = 0; i < salRaw.length; i++) {
      final Map<String, Object?> s = salRaw[i];
      final int amt = LegacyV3MoneyUtils.egpToPiasters(s['amount']);
      if (amt <= 0) continue;
      final String legId =
          (s['id'] ?? 'sal_${i}_${s['username'] ?? ''}_${s['timestamp'] ?? ''}')
              .toString();
      final String id = LegacyV3MoneyUtils.detUuid(tenantId, 'salary:$legId');
      final String occurredAt =
          LegacyV3MoneyUtils.normalizeIsoUtc(s['timestamp'], nowIso);
      final String empId = resolveEmployeeUserId(s['username']);
      final String actorId = resolveUserId(s['processedBy']);
      final String rt = (s['type'] ?? '').toString().toLowerCase();
      final String recordType = rt.contains('payment') || rt.contains('settle')
          ? 'settlement'
          : rt.contains('bonus')
              ? 'bonus'
              : 'withdrawal';
      salaryRecords.add(<String, Object?>{
        'id': id, 'tenant_id': tenantId, 'branch_id': branchId,
        'employee_user_id': empId, 'processed_by_user_id': actorId,
        'record_type': recordType, 'amount_piasters': amt,
        'is_settled': recordType == 'settlement' ? 1 : 0, 'is_voided': 0,
        'notes': (s['note'] ?? '').toString().trim(), 'occurred_at': occurredAt,
        'legacy_id': legId, 'created_at': occurredAt,
        'updated_at': nowIso, 'deleted_at': null,
      });
      final String jeId = LegacyV3MoneyUtils.detUuid(tenantId, 'je_sal:$id');
      journalEntries.add(<String, Object?>{
        'id': jeId, 'tenant_id': tenantId, 'branch_id': branchId,
        'entry_kind': recordType == 'settlement'
            ? 'salary_settlement'
            : 'salary_withdrawal',
        'source_entity_type': 'salary_record', 'source_entity_id': id,
        'reversal_of_id': null, 'processed_by_user_id': actorId,
        'memo': 'راتب/مسحوبات مرحّل',
        'posted_at': occurredAt, 'created_at': occurredAt, 'updated_at': nowIso,
      });
      pushLegacyBalancedPair(
        tenantId: tenantId, jeId: jeId,
        debitAccountId: accountIdForCode('5040'),
        creditAccountId: accountIdForCode('1010'),
        amountPiasters: amt, debitMemo: 'رواتب ومكافآت مرحّلة',
        creditMemo: 'صرف راتب مرحّل',
        postedAt: occurredAt, nowIso: nowIso, journalLines: journalLines,
      );
    }

    final List<Map<String, Object?>> auditRaw =
        _asList(legacy['classico_activity_log'])
            .whereType<Map<String, Object?>>()
            .toList();
    final List<Map<String, Object?>> auditLogs = <Map<String, Object?>>[];
    for (int i = 0; i < auditRaw.length; i++) {
      final Map<String, Object?> a = auditRaw[i];
      auditLogs.add(<String, Object?>{
        'id': LegacyV3MoneyUtils.detUuid(tenantId, 'audit:${a['id'] ?? i}'),
        'tenant_id': tenantId, 'branch_id': branchId, 'device_id': null,
        'actor_user_id': resolveUserId(a['user']),
        'action': (a['action'] ?? 'legacy_event').toString(),
        'severity': 'info', 'entity_type': 'legacy_activity',
        'entity_id': a['id']?.toString(),
        'summary': (a['details'] ?? '').toString().trim(),
        'before_json': null, 'after_json': null,
        'created_at': LegacyV3MoneyUtils.normalizeIsoUtc(a['timestamp'], nowIso),
      });
    }

    return <String, Object?>{
      'expenses': expenses,
      'salary_records': salaryRecords,
      'audit_logs': auditLogs,
      'dup_expenses': dupExpenses,
    };
  }

  static List<Map<String, Object?>> buildDailySummaries({
    required String tenantId,
    required String branchId,
    required List<Map<String, Object?>> sessions,
    required List<Map<String, Object?>> loungeInvoices,
    required List<Map<String, Object?>> expenses,
    required List<Map<String, Object?>> salaryRecords,
    required List<Map<String, Object?>> customerLedger,
    required String nowIso,
  }) {
    final Map<String, List<int>> acc = <String, List<int>>{};
    List<int> bucket(String iso) {
      final DateTime utc =
          DateTime.tryParse(iso)?.toUtc() ?? DateTime.now().toUtc();
      final String day = BusinessClock.businessDateKey(utc);
      return acc.putIfAbsent(day, () => List<int>.filled(7, 0));
    }

    for (final Map<String, Object?> s in sessions) {
      if (s['status'] != 'closed') continue;
      final List<int> b = bucket((s['end_time_utc'] ?? s['start_time_utc'])! as String);
      b[0] += s['total_piasters']! as int;
      b[5]++;
    }
    for (final Map<String, Object?> l in loungeInvoices) {
      if (l['status'] != 'closed') continue;
      final List<int> b = bucket((l['closed_at'] ?? l['created_at'])! as String);
      b[1] += l['total_piasters']! as int;
      b[6]++;
    }
    for (final Map<String, Object?> e in expenses) {
      bucket(e['occurred_at']! as String)[3] += e['amount_piasters']! as int;
    }
    for (final Map<String, Object?> sr in salaryRecords) {
      bucket(sr['occurred_at']! as String)[4] += sr['amount_piasters']! as int;
    }
    for (final Map<String, Object?> cl in customerLedger) {
      if (cl['entry_type'] != 'payment') continue;
      bucket(cl['posted_at']! as String)[2] +=
          (cl['amount_piasters']! as int).abs();
    }

    final List<String> days = acc.keys.toList()..sort();
    return days.map((String day) {
      final List<int> b = acc[day]!;
      return <String, Object?>{
        'id': LegacyV3MoneyUtils.detUuid(tenantId, 'daily_summary:$branchId:$day'),
        'tenant_id': tenantId, 'branch_id': branchId, 'summary_date': day,
        'ps_revenue_piasters': b[0], 'lounge_revenue_piasters': b[1],
        'tournament_revenue_piasters': 0, 'credit_collected_piasters': b[2],
        'cogs_piasters': 0, 'expenses_piasters': b[3],
        'salaries_piasters': b[4], 'waste_piasters': 0,
        'net_profit_piasters': b[0] + b[1] - b[3] - b[4],
        'sessions_count': b[5], 'lounge_count': b[6],
        'created_at': nowIso, 'updated_at': nowIso,
      };
    }).toList(growable: false);
  }

  static List<Object?> _asList(Object? raw) =>
      raw is List<Object?> ? raw : const <Object?>[];
}
