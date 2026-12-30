// Builds pre-aggregated Cairo-timezone daily_financial_summaries rows.

import { detUuid, piastersToJsonInt, toCairoDate } from './migration_utils.mjs';

export function buildDailySummaries({
  tenantId,
  branchId,
  sessions,
  loungeInvoices,
  expenses,
  salaryRecords,
  customerLedger,
  tournamentPayments,
  nowIso,
}) {
  const map = new Map();
  const bucket = (dateStr) => {
    if (!map.has(dateStr)) {
      map.set(dateStr, {
        id: detUuid(tenantId, `daily_summary:${branchId || 'all'}:${dateStr}`),
        tenant_id: tenantId,
        branch_id: branchId,
        summary_date: dateStr,
        ps_revenue_piasters: 0n,
        lounge_revenue_piasters: 0n,
        tournament_revenue_piasters: 0n,
        credit_collected_piasters: 0n,
        cogs_piasters: 0n,
        expenses_piasters: 0n,
        salaries_piasters: 0n,
        waste_piasters: 0n,
        sessions_count: 0,
        lounge_count: 0,
      });
    }
    return map.get(dateStr);
  };

  for (const s of sessions) {
    if (s.status !== 'closed') continue;
    const b = bucket(toCairoDate(s.end_time_utc || s.start_time_utc));
    b.ps_revenue_piasters += BigInt(s.total_piasters);
    b.sessions_count += 1;
  }
  for (const l of loungeInvoices) {
    if (l.status !== 'closed') continue;
    const b = bucket(toCairoDate(l.closed_at || l.created_at));
    b.lounge_revenue_piasters += BigInt(l.total_piasters);
    b.lounge_count += 1;
  }
  for (const e of expenses) {
    if (e.is_voided) continue;
    const b = bucket(toCairoDate(e.occurred_at));
    b.expenses_piasters += BigInt(e.amount_piasters);
  }
  for (const sr of salaryRecords) {
    if (sr.is_voided) continue;
    const b = bucket(toCairoDate(sr.occurred_at));
    b.salaries_piasters += BigInt(sr.amount_piasters);
  }
  for (const cl of customerLedger) {
    if (cl.entry_type !== 'payment') continue;
    const b = bucket(toCairoDate(cl.posted_at));
    const amt = BigInt(cl.amount_piasters);
    b.credit_collected_piasters += amt < 0n ? -amt : amt;
  }
  for (const tp of tournamentPayments) {
    const b = bucket(toCairoDate(tp.occurred_at));
    b.tournament_revenue_piasters += BigInt(tp.amount_piasters);
  }

  return [...map.values()]
    .sort((a, b) => a.summary_date.localeCompare(b.summary_date))
    .map((b) => ({
      id: b.id,
      tenant_id: b.tenant_id,
      branch_id: b.branch_id,
      summary_date: b.summary_date,
      ps_revenue_piasters: piastersToJsonInt(b.ps_revenue_piasters),
      lounge_revenue_piasters: piastersToJsonInt(b.lounge_revenue_piasters),
      tournament_revenue_piasters: piastersToJsonInt(b.tournament_revenue_piasters),
      credit_collected_piasters: piastersToJsonInt(b.credit_collected_piasters),
      cogs_piasters: 0,
      expenses_piasters: piastersToJsonInt(b.expenses_piasters),
      salaries_piasters: piastersToJsonInt(b.salaries_piasters),
      waste_piasters: 0,
      net_profit_piasters: piastersToJsonInt(
        b.ps_revenue_piasters +
          b.lounge_revenue_piasters +
          b.tournament_revenue_piasters -
          b.expenses_piasters -
          b.salaries_piasters,
      ),
      sessions_count: b.sessions_count,
      lounge_count: b.lounge_count,
      created_at: nowIso,
      updated_at: nowIso,
    }));
}
