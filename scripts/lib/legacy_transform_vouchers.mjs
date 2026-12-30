// Transforms legacy expenses (deduplicating open+archived overlap),
// salaries (separating employee vs cashier), and immutable audit_logs.

import {
  detUuid,
  egpToPiasters,
  normalizeIsoUtc,
  normalizeLegacyCategory,
  piastersToJsonInt,
} from './migration_utils.mjs';

export function buildExpensesSalariesAudit({
  legacy,
  tenantId,
  branchId,
  resolveUserId,
  resolveEmployeeUserId,
  nowIso,
  stats,
  warnings,
}) {
  const expensesRaw = [
    ...(Array.isArray(legacy.classico_expenses) ? legacy.classico_expenses : []),
    ...(Array.isArray(legacy.classico_archived_expenses) ? legacy.classico_archived_expenses : []),
  ];
  const expenses = [];
  const seenExpenseIds = new Set();
  const journalEntries = [];
  const journalLines = [];

  for (let i = 0; i < expensesRaw.length; i++) {
    const e = expensesRaw[i];
    const amtP = egpToPiasters(e.amount);
    if (amtP <= 0n) {
      warnings.push(`Skipped non-positive legacy expense at index ${i} (${e.amount}).`);
      continue;
    }
    const legId = String(e.id || `exp_${i}_${e.timestamp || ''}`);
    if (seenExpenseIds.has(legId)) {
      if (stats) stats.duplicateExpensesRemoved += 1;
      continue;
    }
    seenExpenseIds.add(legId);
    const id = detUuid(tenantId, `expense:${legId}`);
    const occurredAt = normalizeIsoUtc(e.timestamp, nowIso);
    const actorId = resolveUserId(e.processedBy || e.user);
    expenses.push({
      id,
      tenant_id: tenantId,
      branch_id: branchId,
      category: normalizeLegacyCategory(e.category),
      amount_piasters: piastersToJsonInt(amtP),
      raw_ingredient_id: null,
      purchase_qty_base: null,
      processed_by_user_id: actorId,
      notes: String(e.note || e.reason || '').trim(),
      is_voided: false,
      reversal_entry_id: null,
      occurred_at: occurredAt,
      legacy_id: legId,
      created_at: occurredAt,
      updated_at: nowIso,
      deleted_at: null,
    });

    const jeId = detUuid(tenantId, `je_exp:${id}`);
    journalEntries.push({
      id: jeId,
      tenant_id: tenantId,
      branch_id: branchId,
      entry_kind: 'expense',
      source_entity_type: 'expense',
      source_entity_id: id,
      reversal_of_id: null,
      processed_by_user_id: actorId,
      memo: `مصروف مرحّل (${e.category || 'other'})`,
      posted_at: occurredAt,
      created_at: occurredAt,
      updated_at: nowIso,
    });
    journalLines.push(
      {
        id: detUuid(tenantId, `jl:${jeId}:dr`),
        tenant_id: tenantId,
        journal_entry_id: jeId,
        account_code: '5030',
        amount_piasters: piastersToJsonInt(amtP),
        line_memo: 'مصروف تشغيلي مرحّل',
        created_at: occurredAt,
        updated_at: nowIso,
      },
      {
        id: detUuid(tenantId, `jl:${jeId}:cr`),
        tenant_id: tenantId,
        journal_entry_id: jeId,
        account_code: '1010',
        amount_piasters: piastersToJsonInt(-amtP),
        line_memo: 'صرف من الصندوق مرحّل',
        created_at: occurredAt,
        updated_at: nowIso,
      },
    );
  }

  const salRaw = Array.isArray(legacy.classico_archived_salaries)
    ? legacy.classico_archived_salaries
    : [];
  const salaryRecords = [];
  for (let i = 0; i < salRaw.length; i++) {
    const s = salRaw[i];
    const amtP = egpToPiasters(s.amount);
    if (amtP <= 0n) {
      warnings.push(`Skipped non-positive legacy salary record at index ${i} (${s.amount}).`);
      continue;
    }
    const legId = String(s.id || `sal_${i}_${s.username || ''}_${s.timestamp || ''}`);
    const id = detUuid(tenantId, `salary:${legId}`);
    const occurredAt = normalizeIsoUtc(s.timestamp, nowIso);
    const empId = resolveEmployeeUserId(s.username);
    const actorId = resolveUserId(s.processedBy);
    const rawType = String(s.type || '').toLowerCase();
    const recordType =
      rawType.includes('payment') || rawType.includes('settle')
        ? 'settlement'
        : rawType.includes('bonus')
          ? 'bonus'
          : 'withdrawal';

    salaryRecords.push({
      id,
      tenant_id: tenantId,
      branch_id: branchId,
      employee_user_id: empId,
      processed_by_user_id: actorId,
      record_type: recordType,
      amount_piasters: piastersToJsonInt(amtP),
      is_settled: recordType === 'settlement',
      is_voided: false,
      notes: String(s.note || '').trim(),
      occurred_at: occurredAt,
      legacy_id: legId,
      created_at: occurredAt,
      updated_at: nowIso,
      deleted_at: null,
    });

    const jeId = detUuid(tenantId, `je_sal:${id}`);
    journalEntries.push({
      id: jeId,
      tenant_id: tenantId,
      branch_id: branchId,
      entry_kind: recordType === 'settlement' ? 'salary_settlement' : 'salary_withdrawal',
      source_entity_type: 'salary_record',
      source_entity_id: id,
      reversal_of_id: null,
      processed_by_user_id: actorId,
      memo: `راتب/مسحوبات مرحّل (${recordType})`,
      posted_at: occurredAt,
      created_at: occurredAt,
      updated_at: nowIso,
    });
    journalLines.push(
      {
        id: detUuid(tenantId, `jl:${jeId}:dr`),
        tenant_id: tenantId,
        journal_entry_id: jeId,
        account_code: '5040',
        amount_piasters: piastersToJsonInt(amtP),
        line_memo: 'رواتب ومكافآت مرحّلة',
        created_at: occurredAt,
        updated_at: nowIso,
      },
      {
        id: detUuid(tenantId, `jl:${jeId}:cr`),
        tenant_id: tenantId,
        journal_entry_id: jeId,
        account_code: '1010',
        amount_piasters: piastersToJsonInt(-amtP),
        line_memo: 'صرف راتب/مسحوبات مرحّل',
        created_at: occurredAt,
        updated_at: nowIso,
      },
    );
  }

  const auditRaw = Array.isArray(legacy.classico_activity_log) ? legacy.classico_activity_log : [];
  const auditLogs = auditRaw.map((a, i) => ({
    id: detUuid(tenantId, `audit:${a.id || i}`),
    tenant_id: tenantId,
    branch_id: branchId,
    device_id: null,
    actor_user_id: resolveUserId(a.user),
    action: String(a.action || 'legacy_event').slice(0, 120),
    severity: 'info',
    entity_type: 'legacy_activity',
    entity_id: a.id ? String(a.id) : null,
    summary: String(a.details || '').trim(),
    before_json: null,
    after_json: null,
    created_at: normalizeIsoUtc(a.timestamp, nowIso),
  }));

  return { expenses, salaryRecords, auditLogs, journalEntries, journalLines };
}
