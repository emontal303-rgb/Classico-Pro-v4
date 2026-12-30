// Orchestrates full legacy Classico v3 -> clean Classico Pro v4 transform.
// Preserves 100% of stored user data with ZERO float drift, ZERO plaintext
// passwords, ZERO Base64 images in DB, and 100% balanced double-entry journals.

import crypto from 'node:crypto';
import path from 'node:path';
import {
  detUuid,
  egpToPiasters,
  extractLogoAsset,
  hashPasswordPbkdf2,
  normalizeIsoUtc,
  normalizeMenuCategoryKey,
  piastersToJsonInt,
} from './migration_utils.mjs';
import { buildDevicesAndSessionsRows } from './legacy_transform_sessions.mjs';
import { buildLoungeRows } from './legacy_transform_lounge.mjs';
import { buildCustomerAndLedgerRows } from './legacy_transform_customers.mjs';
import { buildExpensesSalariesAudit } from './legacy_transform_vouchers.mjs';
import { buildDailySummaries } from './legacy_daily_summaries.mjs';
import { buildTournamentRows } from './legacy_transform_tournaments.mjs';

const DEFAULT_ACCOUNTS = [
  ['1010', 'الصندوق / الدرج', 'asset'],
  ['1020', 'فودافون كاش / محفظة', 'asset'],
  ['1030', 'إنستاباي', 'asset'],
  ['1100', 'مخزون الخامات', 'asset'],
  ['1200', 'ذمم العملاء (الآجل)', 'asset'],
  ['2010', 'ذمم الموردين', 'liability'],
  ['2020', 'سلف ومستحقات الموظفين', 'liability'],
  ['3010', 'أرصدة افتتاحية / رأس المال', 'equity'],
  ['4010', 'إيرادات أجهزة بلايستيشن', 'revenue'],
  ['4020', 'إيرادات الكافيه والصالة', 'revenue'],
  ['4030', 'إيرادات البطولات', 'revenue'],
  ['5010', 'تكلفة البضاعة المباعة (COGS)', 'expense'],
  ['5020', 'الهالك والتالف وفروق الجرد', 'expense'],
  ['5030', 'مصروفات تشغيلية', 'expense'],
  ['5040', 'رواتب ومكافآت', 'expense'],
  ['5050', 'عجز / زيادة الصندوق', 'expense'],
];

const DEFAULT_PRICING_TYPES = [
  ['PS4 Single', 4000, 'playstation', 1],
  ['PS4 Multi', 6000, 'playstation', 2],
  ['PS5 Single', 6000, 'playstation', 3],
  ['PS5 Multi', 8000, 'playstation', 4],
  ['بلياردو', 5000, 'table', 5],
  ['تنس طاولة', 4000, 'table', 6],
];

const ALL_RBAC_KEYS = [
  'monitoring', 'lounge', 'customers', 'expenses', 'menu', 'gamepad',
  'archive', 'archive_devices', 'archive_lounge', 'archive_customers',
  'archive_expenses', 'archive_salaries', 'archive_tournaments', 'archive_global',
  'settings', 'settings_staff', 'settings_salaries', 'settings_journal',
  'settings_reports', 'settings_analytics', 'settings_activity',
  'settings_identity', 'settings_system', 'settings_subscription',
];

function convertPermissions(rawPerms, isAdmin) {
  const modules = {};
  for (const key of ALL_RBAC_KEYS) {
    let level = isAdmin ? 'full' : 'hidden';
    if (!isAdmin && rawPerms && typeof rawPerms === 'object') {
      const v = rawPerms[key];
      if (v === 'full' || v === 'edit' || v === true) level = 'full';
      else if (v === 'view' || v === 'read') level = 'view';
    }
    modules[key] = { level, view: level !== 'hidden', edit: level === 'full' };
  }
  return { schema_version: 2, modules };
}

export function transformLegacySnapshot({
  legacy,
  legacyMachineId,
  masterDeviceSerial,
  subscription = null,
  assetsOutDir = null,
  nowIso = new Date().toISOString(),
  pbkdf2Iterations = 120000,
}) {
  const warnings = [];
  const stats = {
    duplicatePaymentsRemoved: 0,
    duplicateDebtsRemoved: 0,
    duplicateExpensesRemoved: 0,
    legacySystemLedgerRows: 0,
    synthesizedDevices: 0,
    synthesizedUsers: 0,
    longSessionsOver24h: 0,
  };

  const settings = legacy.classico_app_settings || {};
  const sub = subscription || legacy.classico_subscription || {};
  const cleanSerial = String(masterDeviceSerial || `CP-WIN-MIG-${legacyMachineId}`)
    .replace(/\s+/g, '')
    .toUpperCase();
  const tenantId = detUuid('tenant', legacyMachineId || cleanSerial);
  const branchId = detUuid(tenantId, 'branch:MAIN');
  const businessName = String(settings.appName || sub.business_name || 'Classico Pro').trim() || 'Classico Pro';

  const logoDir = assetsOutDir ? path.join(assetsOutDir, tenantId) : null;
  const logoAsset = extractLogoAsset(settings.appLogo, tenantId, logoDir);
  if (settings.appLogo && !logoAsset) {
    warnings.push('Legacy appLogo was present but could not be decoded as an image.');
  } else if (logoAsset && logoAsset.mime === 'image/jpeg') {
    warnings.push('Extracted legacy logo is JPEG (mislabelled PNG data URL); convert to WebP/PNG before uploading to tenant-media bucket.');
  }

  const maxDevices = Math.min(50, Math.max(1, Math.trunc(Number(sub.max_devices || 1) || 1)));
  const licenseStatus =
    sub.status === 'suspended' || sub.status === 'revoked' ? sub.status : 'active';

  const tenants = [
    {
      id: tenantId,
      business_name: businessName,
      master_device_serial: cleanSerial,
      logo_object_key: logoAsset?.objectKey ?? null,
      logo_content_hash: logoAsset?.contentHash ?? null,
      license_status: licenseStatus,
      max_devices: maxDevices,
      multi_branch_enabled: false,
      page_visibility_json:
        settings.pageVisibility && typeof settings.pageVisibility === 'object'
          ? settings.pageVisibility
          : {},
      settings_json: {
        last_journal_closure_utc: legacy.classico_last_journal_closure || null,
        legacy_plan_type: sub.plan_type || null,
        migrated_at_utc: nowIso,
      },
      legacy_machine_id: legacyMachineId || null,
      created_at: normalizeIsoUtc(sub.created_at, nowIso),
      updated_at: nowIso,
      deleted_at: null,
    },
  ];

  const branches = [
    {
      id: branchId,
      tenant_id: tenantId,
      name: 'الفرع الرئيسي',
      code: 'MAIN',
      address: null,
      phone: null,
      is_main: true,
      is_active: true,
      created_at: nowIso,
      updated_at: nowIso,
      deleted_at: null,
    },
  ];

  const licenseControls = [
    {
      device_serial: cleanSerial,
      tenant_id: tenantId,
      business_name: businessName,
      status: licenseStatus,
      base_expires_at: sub.expires_at ? normalizeIsoUtc(sub.expires_at, nowIso) : null,
      override_expires_at: null,
      adjust_days: 0,
      max_devices: maxDevices,
      reason: sub.expires_at ? `Migrated from legacy (${sub.plan_type || 'plan'})` : null,
      created_at: normalizeIsoUtc(sub.created_at, nowIso),
      updated_at: nowIso,
    },
  ];

  const users = [];
  const userIdByKey = new Map();
  let defaultAdminUserId = null;
  const rawUsers = legacy.classico_users && typeof legacy.classico_users === 'object'
    ? legacy.classico_users
    : {};
  for (const [keyName, u] of Object.entries(rawUsers)) {
    const uname = String(u.username || keyName).trim();
    const unameLower = uname.toLowerCase();
    const isAdmin = u.role === 'manager' || u.role === 'admin' || unameLower === 'admin';
    const uid = detUuid(tenantId, `user:${unameLower}`);
    if (isAdmin && !defaultAdminUserId) defaultAdminUserId = uid;
    const rawPw = typeof u.password === 'string' && u.password.length > 0
      ? u.password
      : crypto.randomBytes(18).toString('base64url');
    const baseSalaryP = egpToPiasters(u.salaryAmount ?? u.baseSalary ?? 0);
    const cycle = String(u.salaryType || u.salaryCycle || 'monthly').toLowerCase().includes('week')
      ? 'weekly'
      : 'monthly';
    users.push({
      id: uid,
      tenant_id: tenantId,
      branch_id: branchId,
      username: unameLower,
      display_name: uname,
      password_hash: hashPasswordPbkdf2(rawPw, { iterations: pbkdf2Iterations }),
      pin_hash: null,
      role: isAdmin ? 'admin' : 'cashier',
      base_salary_piasters: piastersToJsonInt(baseSalaryP < 0n ? 0n : baseSalaryP),
      salary_cycle: cycle,
      permissions_json: convertPermissions(u.permissions, isAdmin),
      is_active: true,
      is_protected_admin: unameLower === 'admin' || (isAdmin && defaultAdminUserId === uid),
      joined_at: normalizeIsoUtc(u.createdAt || u.joinedAt, nowIso),
      legacy_id: String(u.id || keyName),
      created_at: normalizeIsoUtc(u.createdAt || u.joinedAt, nowIso),
      updated_at: nowIso,
      deleted_at: null,
    });
    userIdByKey.set(keyName.trim().toLowerCase(), uid);
    userIdByKey.set(unameLower, uid);
  }
  if (!defaultAdminUserId) {
    defaultAdminUserId = detUuid(tenantId, 'user:admin_fallback');
    users.unshift({
      id: defaultAdminUserId,
      tenant_id: tenantId,
      branch_id: branchId,
      username: 'admin',
      display_name: 'المدير العام',
      password_hash: hashPasswordPbkdf2(crypto.randomBytes(18).toString('base64url'), {
        iterations: pbkdf2Iterations,
      }),
      pin_hash: null,
      role: 'admin',
      base_salary_piasters: 0,
      salary_cycle: 'monthly',
      permissions_json: convertPermissions(null, true),
      is_active: true,
      is_protected_admin: true,
      joined_at: nowIso,
      legacy_id: 'admin_fallback',
      created_at: nowIso,
      updated_at: nowIso,
      deleted_at: null,
    });
    userIdByKey.set('admin', defaultAdminUserId);
    warnings.push('No admin/manager user existed; created fallback admin account (reset password after login).');
  }

  const resolveUserId = (rawName) => userIdByKey.get(String(rawName || '').trim().toLowerCase()) ?? defaultAdminUserId;
  const resolveEmployeeUserId = (rawName) => {
    const key = String(rawName || '').trim().toLowerCase();
    if (!key) return defaultAdminUserId;
    if (userIdByKey.has(key)) return userIdByKey.get(key);
    const synthId = detUuid(tenantId, `user_archived:${key}`);
    users.push({
      id: synthId,
      tenant_id: tenantId,
      branch_id: branchId,
      username: `archived_${synthId.slice(0, 8)}`,
      display_name: String(rawName).trim(),
      password_hash: hashPasswordPbkdf2(crypto.randomBytes(24).toString('base64url'), {
        iterations: pbkdf2Iterations,
      }),
      pin_hash: null,
      role: 'cashier',
      base_salary_piasters: 0,
      salary_cycle: 'monthly',
      permissions_json: convertPermissions(null, false),
      is_active: false,
      is_protected_admin: false,
      joined_at: nowIso,
      legacy_id: `archived:${String(rawName).trim()}`,
      created_at: nowIso,
      updated_at: nowIso,
      deleted_at: nowIso,
    });
    userIdByKey.set(key, synthId);
    stats.synthesizedUsers += 1;
    return synthId;
  };

  const accountIdByCode = new Map();
  const ledgerAccounts = DEFAULT_ACCOUNTS.map(([code, name, account_type]) => {
    const id = detUuid(tenantId, `acct:${code}`);
    accountIdByCode.set(code, id);
    return { id, tenant_id: tenantId, code, name, account_type, is_system: true, created_at: nowIso, updated_at: nowIso, deleted_at: null };
  });

  const devicePricingTypes = DEFAULT_PRICING_TYPES.map(([name, rate, category, sort_order]) => ({
    id: detUuid(tenantId, `pricing:${name}`),
    tenant_id: tenantId,
    name,
    hourly_rate_piasters: rate,
    category,
    sort_order,
    is_active: true,
    created_at: nowIso,
    updated_at: nowIso,
    deleted_at: null,
  }));

  const menuRaw = Array.isArray(legacy.classico_menu) ? legacy.classico_menu : [];
  const menuIdByLegacy = new Map();
  const menuItems = menuRaw.map((m, i) => {
    const legId = String(m.id ?? `menu_${i}`);
    const id = detUuid(tenantId, `menu:${legId}`);
    menuIdByLegacy.set(legId, id);
    return {
      id,
      tenant_id: tenantId,
      name: String(m.name || 'صنف').trim() || 'صنف',
      category_key: normalizeMenuCategoryKey(m.name),
      sale_price_piasters: piastersToJsonInt(egpToPiasters(m.price)),
      is_direct_stock: false,
      direct_ingredient_id: null,
      is_active: true,
      legacy_id: legId,
      created_at: nowIso,
      updated_at: nowIso,
      deleted_at: null,
    };
  });

  const sessRes = buildDevicesAndSessionsRows({
    legacy, tenantId, branchId, menuIdByLegacy, defaultAdminUserId, resolveUserId, nowIso, stats, warnings,
  });
  const loungeRes = buildLoungeRows({
    legacy, tenantId, branchId, menuIdByLegacy, defaultAdminUserId, resolveUserId, nowIso,
  });
  const custRes = buildCustomerAndLedgerRows({
    legacy, tenantId, branchId, resolveUserId, nowIso, stats, warnings,
  });
  const expSalRes = buildExpensesSalariesAudit({
    legacy, tenantId, branchId, resolveUserId, resolveEmployeeUserId, nowIso, stats, warnings,
  });
  const tournRes = buildTournamentRows({ legacy, tenantId, branchId, resolveUserId, nowIso });

  const allJournalEntries = [...sessRes.journalEntries, ...loungeRes.journalEntries, ...custRes.journalEntries, ...expSalRes.journalEntries];
  const allJournalLines = [...sessRes.journalLines, ...loungeRes.journalLines, ...custRes.journalLines, ...expSalRes.journalLines].map((jl) => {
    const accountId = accountIdByCode.get(jl.account_code);
    if (!accountId) throw new Error(`UNKNOWN_ACCOUNT_CODE: ${jl.account_code}`);
    return {
      id: jl.id,
      tenant_id: jl.tenant_id,
      journal_entry_id: jl.journal_entry_id,
      account_id: accountId,
      amount_piasters: jl.amount_piasters,
      line_memo: jl.line_memo,
      created_at: jl.created_at,
      updated_at: jl.updated_at,
    };
  });

  const sumByEntry = new Map();
  for (const jl of allJournalLines) {
    sumByEntry.set(jl.journal_entry_id, (sumByEntry.get(jl.journal_entry_id) ?? 0n) + BigInt(jl.amount_piasters));
  }
  for (const je of allJournalEntries) {
    const s = sumByEntry.get(je.id) ?? 0n;
    if (s !== 0n) throw new Error(`UNBALANCED_MIGRATION_JOURNAL: ${je.id} sums to ${s}`);
  }

  const dailyFinancialSummaries = buildDailySummaries({
    tenantId,
    branchId,
    sessions: sessRes.sessions,
    loungeInvoices: loungeRes.loungeInvoices,
    expenses: expSalRes.expenses,
    salaryRecords: expSalRes.salaryRecords,
    customerLedger: custRes.customerLedger,
    tournamentPayments: tournRes.tournamentPayments,
    nowIso,
  });

  return {
    meta: { tenant_id: tenantId, legacy_machine_id: legacyMachineId || null, master_device_serial: cleanSerial, business_name: businessName, generated_at_utc: nowIso, logo_asset: logoAsset, stats, warnings },
    tables: {
      tenants, branches, users, ledger_accounts: ledgerAccounts, device_pricing_types: devicePricingTypes,
      gaming_devices: sessRes.gamingDevices, customers: custRes.customers, menu_items: menuItems,
      sessions: sessRes.sessions, session_orders: sessRes.sessionOrders,
      lounge_invoices: loungeRes.loungeInvoices, lounge_invoice_items: loungeRes.loungeInvoiceItems,
      customer_ledger: custRes.customerLedger, expenses: expSalRes.expenses, salary_records: expSalRes.salaryRecords,
      tournaments: tournRes.tournaments, tournament_players: tournRes.tournamentPlayers,
      tournament_matches: tournRes.tournamentMatches, tournament_payments: tournRes.tournamentPayments,
      journal_entries: allJournalEntries, journal_lines: allJournalLines,
      daily_financial_summaries: dailyFinancialSummaries, license_controls: licenseControls, audit_logs: expSalRes.auditLogs,
    },
  };
}
