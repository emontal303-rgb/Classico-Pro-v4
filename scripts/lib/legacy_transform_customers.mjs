// Unifies legacy clientsDir + customers + archived_customers while deduplicating
// repeated payment & debt snapshots into append-only customer_ledger + balanced journals.

import {
  detUuid,
  egpToPiasters,
  normalizeIsoUtc,
  piastersToJsonInt,
} from './migration_utils.mjs';

export function buildCustomerAndLedgerRows({
  legacy,
  tenantId,
  branchId,
  resolveUserId,
  nowIso,
  stats,
  warnings,
}) {
  const clientsDir = Array.isArray(legacy.classico_clients_dir) ? legacy.classico_clients_dir : [];
  const activeList = Array.isArray(legacy.classico_customers) ? legacy.classico_customers : [];
  const archivedList = Array.isArray(legacy.classico_archived_customers)
    ? legacy.classico_archived_customers
    : [];

  const customerByLegacyId = new Map();
  const customerByNameKey = new Map();
  const customers = [];
  const seenLedgerKeys = new Set();
  const customerLedger = [];
  const journalEntries = [];
  const journalLines = [];
  const normNameKey = (s) => String(s || '').trim().replace(/\s+/g, ' ').toLowerCase();

  const ensureCustomer = (raw, { isArchived, matchByName = false }) => {
    const legId = String(raw.originalCustomerId || raw.id || raw.name || '').trim();
    if (!legId) return null;
    if (customerByLegacyId.has(legId)) return customerByLegacyId.get(legId);
    const nameKey = normNameKey(raw.name);
    if (matchByName && nameKey && customerByNameKey.has(nameKey)) {
      const existing = customerByNameKey.get(nameKey);
      customerByLegacyId.set(legId, existing);
      return existing;
    }
    const id = detUuid(tenantId, `customer:${legId}`);
    const row = {
      id,
      tenant_id: tenantId,
      name: String(raw.name || 'عميل').trim() || 'عميل',
      phone: raw.phone ? String(raw.phone).trim() : null,
      credit_limit_piasters: 0,
      balance_piasters: 0,
      is_archived: Boolean(isArchived),
      notes: null,
      legacy_id: legId,
      created_at: normalizeIsoUtc(raw.createdAt || raw.archivedAt, nowIso),
      updated_at: nowIso,
      deleted_at: null,
    };
    customerByLegacyId.set(legId, row);
    if (nameKey && !customerByNameKey.has(nameKey)) customerByNameKey.set(nameKey, row);
    customers.push(row);
    return row;
  };

  for (const c of activeList) {
    const row = ensureCustomer(c, { isArchived: false });
    if (row) row.is_archived = false;
  }
  // Merge clientsDir into existing unified customers by ID or normalized name (fixes duplicate row).
  for (const dir of clientsDir) ensureCustomer(dir, { isArchived: false, matchByName: true });
  for (const a of archivedList) ensureCustomer(a, { isArchived: true });

  const runningByCust = new Map();
  const processEntries = (rawCustomer, fromArchived) => {
    const legCustId = String(rawCustomer.originalCustomerId || rawCustomer.id || rawCustomer.name || '').trim();
    const cust = customerByLegacyId.get(legCustId);
    if (!cust) return;
    const entries = Array.isArray(rawCustomer.ledger) ? rawCustomer.ledger : [];
    const sorted = [...entries].sort((x, y) =>
      normalizeIsoUtc(x.timestamp, nowIso).localeCompare(normalizeIsoUtc(y.timestamp, nowIso)),
    );

    for (const e of sorted) {
      const rawType = String(e.type || 'debt').toLowerCase().trim();
      const rawAmtP = egpToPiasters(e.amount);
      if (rawAmtP === 0n) continue;
      const absAmtP = rawAmtP < 0n ? -rawAmtP : rawAmtP;
      const isPayment = rawType === 'payment' || rawType === 'pay' || rawType === 'settlement' || rawAmtP < 0n;
      const postedAt = normalizeIsoUtc(e.timestamp, nowIso);
      const entryIdKey = e.id ? `id:${String(e.id)}` : `sig:${rawType}:${postedAt}:${absAmtP}`;
      const dedupeKey = `${cust.id}|${entryIdKey}`;
      const sigFallbackKey = `${cust.id}|sig:${isPayment ? 'pay' : 'debt'}:${postedAt}:${absAmtP}`;

      if (seenLedgerKeys.has(dedupeKey) || seenLedgerKeys.has(sigFallbackKey)) {
        if (fromArchived) {
          if (isPayment) stats.duplicatePaymentsRemoved += 1;
          else stats.duplicateDebtsRemoved += 1;
        }
        continue;
      }
      seenLedgerKeys.add(dedupeKey);
      seenLedgerKeys.add(sigFallbackKey);

      const signedP = isPayment ? -absAmtP : absAmtP;
      const nextBal = (runningByCust.get(cust.id) ?? 0n) + signedP;
      runningByCust.set(cust.id, nextBal);

      const ledgerId = detUuid(tenantId, `cust_ledger:${cust.legacy_id}:${entryIdKey}`);
      const processedById = resolveUserId(e.processedBy || e.user);
      const origActorNote = (e.processedBy || e.user) ? '' : ' [legacy_actor=System]';
      if (!e.processedBy && !e.user) stats.legacySystemLedgerRows += 1;

      customerLedger.push({
        id: ledgerId,
        tenant_id: tenantId,
        branch_id: branchId,
        customer_id: cust.id,
        entry_type: isPayment ? 'payment' : 'opening_balance',
        amount_piasters: piastersToJsonInt(signedP),
        running_balance_piasters: piastersToJsonInt(nextBal),
        source_entity_type: 'legacy_customer_ledger',
        source_entity_id: ledgerId,
        reversal_of_id: null,
        processed_by_user_id: processedById,
        description: `${String(e.note || (isPayment ? 'سداد نقدي (مرحل)' : 'رصيد آجل (مرحل)')).trim()}${origActorNote}`,
        posted_at: postedAt,
        legacy_id: e.id ? String(e.id) : null,
        created_at: postedAt,
        updated_at: nowIso,
      });

      const jeId = detUuid(tenantId, `je_cust:${ledgerId}`);
      journalEntries.push({
        id: jeId,
        tenant_id: tenantId,
        branch_id: branchId,
        entry_kind: isPayment ? 'customer_payment' : 'opening_balance',
        source_entity_type: 'customer_ledger',
        source_entity_id: ledgerId,
        reversal_of_id: null,
        processed_by_user_id: processedById,
        memo: `ترحيل حركة عميل (${cust.name})`,
        posted_at: postedAt,
        created_at: postedAt,
        updated_at: nowIso,
      });
      if (isPayment) {
        journalLines.push(
          {
            id: detUuid(tenantId, `jl:${jeId}:dr`),
            tenant_id: tenantId,
            journal_entry_id: jeId,
            account_code: '1010',
            amount_piasters: piastersToJsonInt(absAmtP),
            line_memo: 'تحصيل آجل مرحّل',
            created_at: postedAt,
            updated_at: nowIso,
          },
          {
            id: detUuid(tenantId, `jl:${jeId}:cr`),
            tenant_id: tenantId,
            journal_entry_id: jeId,
            account_code: '1200',
            amount_piasters: piastersToJsonInt(-absAmtP),
            line_memo: 'تخفيض ذمم عميل مرحّل',
            created_at: postedAt,
            updated_at: nowIso,
          },
        );
      } else {
        journalLines.push(
          {
            id: detUuid(tenantId, `jl:${jeId}:dr`),
            tenant_id: tenantId,
            journal_entry_id: jeId,
            account_code: '1200',
            amount_piasters: piastersToJsonInt(absAmtP),
            line_memo: 'رصيد مديونية افتتاحي مرحّل',
            created_at: postedAt,
            updated_at: nowIso,
          },
          {
            id: detUuid(tenantId, `jl:${jeId}:cr`),
            tenant_id: tenantId,
            journal_entry_id: jeId,
            account_code: '3010',
            amount_piasters: piastersToJsonInt(-absAmtP),
            line_memo: 'مقابل أرصدة عملاء مرحّلة',
            created_at: postedAt,
            updated_at: nowIso,
          },
        );
      }
    }
  };

  for (const c of activeList) processEntries(c, false);
  for (const a of archivedList) processEntries(a, true);
  for (const cust of customers) {
    cust.balance_piasters = piastersToJsonInt(runningByCust.get(cust.id) ?? 0n);
  }
  if (stats.duplicatePaymentsRemoved > 0) {
    warnings.push(
      `Deduplicated ${stats.duplicatePaymentsRemoved} repeated archived payment(s) and ${stats.duplicateDebtsRemoved} repeated archived debt row(s).`,
    );
  }

  return { customers, customerLedger, journalEntries, journalLines };
}
