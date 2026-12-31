// Classico Pro v4 — Sprint 9 Step 4: Exact 0.00 EGP Reconciliation Checker
// Compares legacy source snapshot vs transformed v4 bundle strictly using
// BigInt integer piasters. Exits code 1 if ANY financial discrepancy != 0!

import { egpToPiasters, formatPiastersEgp, readJsonStripBom } from './lib/migration_utils.mjs';

export function computeLegacyMetrics(legacy) {
  const devices = Array.isArray(legacy.classico_devices) ? legacy.classico_devices : [];
  const menu = Array.isArray(legacy.classico_menu) ? legacy.classico_menu : [];
  const history = Array.isArray(legacy.classico_history) ? legacy.classico_history : [];
  const openLounge = Array.isArray(legacy.classico_lounge_invoices) ? legacy.classico_lounge_invoices : [];
  const histLounge = Array.isArray(legacy.classico_lounge_history) ? legacy.classico_lounge_history : [];
  const customers = Array.isArray(legacy.classico_customers) ? legacy.classico_customers : [];
  const clientsDir = Array.isArray(legacy.classico_clients_dir) ? legacy.classico_clients_dir : [];
  const normKey = (s) => String(s || '').trim().replace(/\s+/g, ' ').toLowerCase();
  const seenCustIds = new Set(customers.map((c) => String(c.originalCustomerId || c.id || c.name || '').trim()).filter(Boolean));
  const seenCustNames = new Set(customers.map((c) => normKey(c.name)).filter(Boolean));
  let unifiedActiveCustomers = customers.length;
  for (const d of clientsDir) {
    const legId = String(d.originalCustomerId || d.id || d.name || '').trim();
    const nk = normKey(d.name);
    if (!legId || seenCustIds.has(legId) || (nk && seenCustNames.has(nk))) continue;
    seenCustIds.add(legId);
    if (nk) seenCustNames.add(nk);
    unifiedActiveCustomers += 1;
  }
  const expenses = [
    ...(Array.isArray(legacy.classico_expenses) ? legacy.classico_expenses : []),
    ...(Array.isArray(legacy.classico_archived_expenses) ? legacy.classico_archived_expenses : []),
  ];
  const salaries = Array.isArray(legacy.classico_archived_salaries) ? legacy.classico_archived_salaries : [];

  const openSessions = devices.filter((d) => String(d.status || '').toLowerCase() === 'running' && d.startTime);
  let openSessionOrdersP = 0n;
  for (const d of openSessions) {
    for (const o of d.orders || []) {
      openSessionOrdersP += o.total !== undefined
        ? egpToPiasters(o.total)
        : egpToPiasters(o.price) * BigInt(Math.max(1, Math.trunc(Number(o.qty || 1))));
    }
  }

  let menuPriceSumP = 0n;
  for (const m of menu) menuPriceSumP += egpToPiasters(m.price);

  let histTimeP = 0n, histOrdersP = 0n, histTotalP = 0n;
  for (const h of history) {
    histTimeP += egpToPiasters(h.timeCost);
    histOrdersP += egpToPiasters(h.ordersCost);
    histTotalP += egpToPiasters(h.totalCost);
  }

  let openLoungeSumP = 0n;
  for (const l of openLounge) {
    for (const o of l.orders || []) {
      openLoungeSumP += o.total !== undefined
        ? egpToPiasters(o.total)
        : egpToPiasters(o.price) * BigInt(Math.max(1, Math.trunc(Number(o.qty || 1))));
    }
  }

  let histLoungeSumP = 0n;
  for (const l of histLounge) histLoungeSumP += egpToPiasters(l.total);

  let custDebtP = 0n, custPayP = 0n;
  for (const c of customers) {
    for (const e of c.ledger || []) {
      const a = egpToPiasters(e.amount);
      const abs = a < 0n ? -a : a;
      const t = String(e.type || 'debt').toLowerCase();
      if (t === 'payment' || t === 'pay' || t === 'settlement' || a < 0n) custPayP += abs;
      else custDebtP += abs;
    }
  }

  // Deduplicate open + archived expenses by legacy id (legacy writes new expenses to both arrays!)
  const seenExpIds = new Set();
  let expUniqueCount = 0;
  let expP = 0n;
  for (let i = 0; i < expenses.length; i++) {
    const e = expenses[i];
    const a = egpToPiasters(e.amount);
    if (a <= 0n) continue;
    const legId = String(e.id || `exp_${i}_${e.timestamp || ''}`);
    if (seenExpIds.has(legId)) continue;
    seenExpIds.add(legId);
    expUniqueCount += 1;
    expP += a;
  }

  let salP = 0n;
  for (const s of salaries) {
    const a = egpToPiasters(s.amount);
    if (a > 0n) salP += a;
  }

  return {
    devices_count: BigInt(devices.length),
    open_sessions_count: BigInt(openSessions.length),
    open_session_orders_piasters: openSessionOrdersP,
    menu_count: BigInt(menu.length),
    menu_price_sum_piasters: menuPriceSumP,
    closed_sessions_count: BigInt(history.length),
    closed_sessions_time_piasters: histTimeP,
    closed_sessions_orders_piasters: histOrdersP,
    closed_sessions_total_piasters: histTotalP,
    open_lounge_count: BigInt(openLounge.length),
    open_lounge_total_piasters: openLoungeSumP,
    closed_lounge_count: BigInt(histLounge.length),
    closed_lounge_total_piasters: histLoungeSumP,
    active_customers_count: BigInt(unifiedActiveCustomers),
    customer_debts_piasters: custDebtP,
    customer_payments_piasters: custPayP,
    customer_net_balance_piasters: custDebtP - custPayP,
    expenses_count: BigInt(expUniqueCount),
    expenses_total_piasters: expP,
    salaries_count: BigInt(salaries.filter((s) => egpToPiasters(s.amount) > 0n).length),
    salaries_total_piasters: salP,
  };
}

export function computeV4Metrics(bundle) {
  const t = bundle.tables;
  const activeDevices = t.gaming_devices.filter((d) => d.is_active && !d.deleted_at);
  const openSessions = t.sessions.filter((s) => s.status === 'running');
  const closedSessions = t.sessions.filter((s) => s.status === 'closed');
  const openLounge = t.lounge_invoices.filter((l) => l.status === 'open');
  const closedLounge = t.lounge_invoices.filter((l) => l.status === 'closed');
  const activeCustomers = t.customers.filter((c) => !c.is_archived && !c.deleted_at);

  const sumBig = (arr, fn) => arr.reduce((acc, x) => acc + BigInt(fn(x) ?? 0), 0n);

  const custDebtP = sumBig(
    t.customer_ledger.filter((e) => e.entry_type !== 'payment' && BigInt(e.amount_piasters) > 0n),
    (e) => e.amount_piasters,
  );
  const custPayP = sumBig(
    t.customer_ledger.filter((e) => e.entry_type === 'payment'),
    (e) => {
      const v = BigInt(e.amount_piasters);
      return v < 0n ? -v : v;
    },
  );
  const custBalSumP = sumBig(activeCustomers, (c) => c.balance_piasters);

  // Security / integrity checks
  const plaintextUsers = t.users.filter((u) => !String(u.password_hash || '').startsWith('pbkdf2_sha256$')).length;
  const base64InSettings = JSON.stringify(t.tenants).includes('data:image/') ? 1 : 0;

  const entrySums = new Map();
  for (const jl of t.journal_lines) {
    entrySums.set(jl.journal_entry_id, (entrySums.get(jl.journal_entry_id) ?? 0n) + BigInt(jl.amount_piasters));
  }
  const unbalancedJournals = [...entrySums.values()].filter((s) => s !== 0n).length;

  return {
    devices_count: BigInt(activeDevices.length),
    open_sessions_count: BigInt(openSessions.length),
    open_session_orders_piasters: sumBig(openSessions, (s) => s.orders_total_piasters),
    menu_count: BigInt(t.menu_items.length),
    menu_price_sum_piasters: sumBig(t.menu_items, (m) => m.sale_price_piasters),
    closed_sessions_count: BigInt(closedSessions.length),
    closed_sessions_time_piasters: sumBig(closedSessions, (s) => s.time_cost_piasters),
    closed_sessions_orders_piasters: sumBig(closedSessions, (s) => s.orders_total_piasters),
    closed_sessions_total_piasters: sumBig(closedSessions, (s) => s.total_piasters),
    open_lounge_count: BigInt(openLounge.length),
    open_lounge_total_piasters: sumBig(openLounge, (l) => l.total_piasters),
    closed_lounge_count: BigInt(closedLounge.length),
    closed_lounge_total_piasters: sumBig(closedLounge, (l) => l.total_piasters),
    active_customers_count: BigInt(activeCustomers.length),
    customer_debts_piasters: custDebtP,
    customer_payments_piasters: custPayP,
    customer_net_balance_piasters: custBalSumP,
    expenses_count: BigInt(t.expenses.length),
    expenses_total_piasters: sumBig(t.expenses, (e) => e.amount_piasters),
    salaries_count: BigInt(t.salary_records.length),
    salaries_total_piasters: sumBig(t.salary_records, (s) => s.amount_piasters),
    plaintext_password_users: BigInt(plaintextUsers),
    base64_in_db: BigInt(base64InSettings),
    unbalanced_journal_entries: BigInt(unbalancedJournals),
  };
}

export function reconcile(legacy, bundle) {
  const src = computeLegacyMetrics(legacy);
  const dst = computeV4Metrics(bundle);
  const rows = [];
  let hasError = false;

  for (const key of Object.keys(src)) {
    const isMoney = key.endsWith('_piasters');
    const diff = dst[key] - src[key];
    const ok = diff === 0n;
    if (!ok) hasError = true;
    rows.push({
      metric: key,
      legacy: isMoney ? `${formatPiastersEgp(src[key])} EGP` : src[key].toString(),
      v4: isMoney ? `${formatPiastersEgp(dst[key])} EGP` : dst[key].toString(),
      diff: isMoney ? `${formatPiastersEgp(diff)} EGP` : diff.toString(),
      ok,
    });
  }

  for (const secKey of ['plaintext_password_users', 'base64_in_db', 'unbalanced_journal_entries']) {
    const ok = dst[secKey] === 0n;
    if (!ok) hasError = true;
    rows.push({
      metric: secKey,
      legacy: '—',
      v4: dst[secKey].toString(),
      diff: ok ? '0' : 'FAIL',
      ok,
    });
  }

  return {
    ok: !hasError,
    rows,
    stats: bundle.meta.stats,
    warnings: bundle.meta.warnings,
  };
}

export function printReconciliationReport(label, report) {
  console.log(`\n=== RECONCILIATION REPORT: ${label} ===`);
  for (const r of report.rows) {
    const tag = r.ok ? 'OK  ' : 'FAIL';
    console.log(`[${tag}] ${r.metric.padEnd(32)} legacy=${r.legacy.padEnd(16)} v4=${r.v4.padEnd(16)} diff=${r.diff}`);
  }
  if (report.stats) {
    console.log('Stats:', JSON.stringify(report.stats));
  }
  for (const w of report.warnings || []) {
    console.log(`WARN: ${w}`);
  }
  console.log(`RESULT: ${report.ok ? 'PASS (0.00 EGP discrepancy!)' : 'FAIL — discrepancies detected!'}\n`);
}

if (import.meta.url === `file://${process.argv[1]?.replace(/\\/g, '/')}`) {
  const legacyPath = process.argv[2];
  const bundlePath = process.argv[3];
  if (!legacyPath || !bundlePath) {
    console.error('Usage: node scripts/reconcile_legacy_vs_v4.mjs <legacy_db.json> <v4_bundle.json>');
    process.exit(1);
  }
  const rep = reconcile(readJsonStripBom(legacyPath), readJsonStripBom(bundlePath));
  printReconciliationReport(bundlePath, rep);
  process.exit(rep.ok ? 0 : 1);
}
