// Transforms open lounge invoices and closed lounge invoice history
// with balanced double-entry journal lines (`1010`/`1020`/`1030`/`1200` ↔ `4020`).

import {
  detUuid,
  egpToPiasters,
  normalizeIsoUtc,
  piastersToJsonInt,
} from './migration_utils.mjs';

export function buildLoungeRows({
  legacy,
  tenantId,
  branchId,
  menuIdByLegacy,
  defaultAdminUserId,
  resolveUserId,
  nowIso,
}) {
  const loungeInvoices = [];
  const loungeInvoiceItems = [];
  const journalEntries = [];
  const journalLines = [];

  const openLounge = Array.isArray(legacy.classico_lounge_invoices) ? legacy.classico_lounge_invoices : [];
  for (let i = 0; i < openLounge.length; i++) {
    const l = openLounge[i];
    const legId = String(l.id || `lopen_${i}`);
    const id = detUuid(tenantId, `lounge_open:${legId}`);
    const startUtc = normalizeIsoUtc(l.startTime, nowIso);
    const orders = Array.isArray(l.orders) ? l.orders : [];
    let sumP = 0n;
    for (let oi = 0; oi < orders.length; oi++) {
      const o = orders[oi];
      const qty = Math.max(1, Math.trunc(Number(o.qty || 1)));
      const unitP = egpToPiasters(o.price);
      const lineP = o.total !== undefined ? egpToPiasters(o.total) : unitP * BigInt(qty);
      sumP += lineP;
      loungeInvoiceItems.push({
        id: detUuid(tenantId, `litem_open:${id}:${oi}`),
        tenant_id: tenantId,
        lounge_invoice_id: id,
        menu_item_id: o.itemId ? (menuIdByLegacy.get(String(o.itemId)) ?? null) : null,
        item_name_snapshot: String(o.name || 'طلب').trim(),
        unit_price_piasters: piastersToJsonInt(unitP),
        qty,
        total_piasters: piastersToJsonInt(lineP),
        modifiers_json: [],
        origin_session_id: null,
        processed_by_user_id: defaultAdminUserId,
        created_at: startUtc,
        updated_at: nowIso,
        deleted_at: null,
      });
    }
    loungeInvoices.push({
      id,
      tenant_id: tenantId,
      branch_id: branchId,
      table_label: String(l.name || `فاتورة #${i + 1}`).trim(),
      status: 'open',
      payment_status: 'open',
      total_piasters: piastersToJsonInt(sumP),
      paid_cash_piasters: 0,
      paid_digital_piasters: 0,
      customer_id: null,
      origin_invoice_id: null,
      origin_session_id: null,
      processed_by_user_id: defaultAdminUserId,
      closed_at: null,
      notes: null,
      version: 1,
      legacy_id: `open:${legId}`,
      created_at: startUtc,
      updated_at: nowIso,
      deleted_at: null,
    });
  }

  const histLounge = Array.isArray(legacy.classico_lounge_history) ? legacy.classico_lounge_history : [];
  for (let i = 0; i < histLounge.length; i++) {
    const l = histLounge[i];
    const startUtc = normalizeIsoUtc(l.startTime || l.timestamp, nowIso);
    const closedUtc = normalizeIsoUtc(l.endTime || l.timestamp, startUtc);
    const totalP = egpToPiasters(l.total);
    const id = detUuid(tenantId, `lounge_hist:${i}:${l.name || ''}:${closedUtc}:${totalP}`);
    const actorId = resolveUserId(l.processedBy);
    const orders = Array.isArray(l.orders) ? l.orders : [];
    for (let oi = 0; oi < orders.length; oi++) {
      const o = orders[oi];
      const qty = Math.max(1, Math.trunc(Number(o.qty || 1)));
      const unitP = egpToPiasters(o.price);
      const lineP = o.total !== undefined ? egpToPiasters(o.total) : unitP * BigInt(qty);
      loungeInvoiceItems.push({
        id: detUuid(tenantId, `litem_hist:${id}:${oi}`),
        tenant_id: tenantId,
        lounge_invoice_id: id,
        menu_item_id: o.itemId ? (menuIdByLegacy.get(String(o.itemId)) ?? null) : null,
        item_name_snapshot: String(o.name || 'طلب').trim(),
        unit_price_piasters: piastersToJsonInt(unitP),
        qty,
        total_piasters: piastersToJsonInt(lineP),
        modifiers_json: [],
        origin_session_id: null,
        processed_by_user_id: actorId,
        created_at: closedUtc,
        updated_at: nowIso,
        deleted_at: null,
      });
    }
    const rawPay = String(l.paymentType || 'cash').toLowerCase();
    const payStatus = ['cash', 'instapay', 'wallet', 'split', 'credit'].includes(rawPay) ? rawPay : 'cash';
    loungeInvoices.push({
      id,
      tenant_id: tenantId,
      branch_id: branchId,
      table_label: String(l.name || `فاتورة #${i + 1}`).trim(),
      status: 'closed',
      payment_status: payStatus,
      total_piasters: piastersToJsonInt(totalP),
      paid_cash_piasters: payStatus === 'cash' ? piastersToJsonInt(totalP) : 0,
      paid_digital_piasters: payStatus === 'instapay' || payStatus === 'wallet' ? piastersToJsonInt(totalP) : 0,
      customer_id: null,
      origin_invoice_id: null,
      origin_session_id: null,
      processed_by_user_id: actorId,
      closed_at: closedUtc,
      notes: null,
      version: 1,
      legacy_id: `hist:${i}`,
      created_at: startUtc,
      updated_at: nowIso,
      deleted_at: null,
    });
    if (totalP > 0n) {
      const jeId = detUuid(tenantId, `je_lounge:${id}`);
      const assetCode = payStatus === 'instapay' ? '1030' : payStatus === 'wallet' ? '1020' : payStatus === 'credit' ? '1200' : '1010';
      journalEntries.push({
        id: jeId,
        tenant_id: tenantId,
        branch_id: branchId,
        entry_kind: payStatus === 'credit' ? 'credit_sale' : 'lounge_sale',
        source_entity_type: 'lounge_invoice',
        source_entity_id: id,
        reversal_of_id: null,
        processed_by_user_id: actorId,
        memo: `فاتورة صالة مرحّلة (${l.name || ''})`,
        posted_at: closedUtc,
        created_at: closedUtc,
        updated_at: nowIso,
      });
      journalLines.push(
        {
          id: detUuid(tenantId, `jl:${jeId}:dr`),
          tenant_id: tenantId,
          journal_entry_id: jeId,
          account_code: assetCode,
          amount_piasters: piastersToJsonInt(totalP),
          line_memo: 'تحصيل فاتورة صالة مرحّلة',
          created_at: closedUtc,
          updated_at: nowIso,
        },
        {
          id: detUuid(tenantId, `jl:${jeId}:cr`),
          tenant_id: tenantId,
          journal_entry_id: jeId,
          account_code: '4020',
          amount_piasters: piastersToJsonInt(-totalP),
          line_memo: 'إيراد صالة مرحّل',
          created_at: closedUtc,
          updated_at: nowIso,
        },
      );
    }
  }

  return { loungeInvoices, loungeInvoiceItems, journalEntries, journalLines };
}
