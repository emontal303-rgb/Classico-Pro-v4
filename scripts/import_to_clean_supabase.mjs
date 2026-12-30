// Classico Pro v4 — Sprint 9 Step 3: Idempotent Import to Clean Supabase
// Supports TWO safe modes:
//   --dry-run   : transforms data into gitignored `migration_exports/` bundle,
//                 extracts logo file, verifies PBKDF2 + double-entry SUM==0 +
//                 EXACT 0.00 EGP reconciliation (ZERO network calls!).
//   --apply     : uploads ONLY to the brand-new Classico clean Supabase project
//                 (hard-blocks CountMarble & Legacy refs!).
//
// Usage:
//   # Dry-run on local legacy database.json:
//   node scripts/import_to_clean_supabase.mjs --dry-run --local "C:\Users\Ayman\Desktop\Classico app\database.json"
//
//   # Dry-run on full exported cloud directory:
//   node scripts/import_to_clean_supabase.mjs --dry-run --export-dir migration_exports/legacy_export_XXXX
//
//   # Apply to NEW clean Classico Supabase project (after creating & migrating it!):
//   $env:TARGET_SUPABASE_URL="https://YOUR_NEW_CLASSICO_REF.supabase.co"
//   $env:TARGET_SUPABASE_SERVICE_ROLE_KEY="..."
//   node scripts/import_to_clean_supabase.mjs --apply --export-dir migration_exports/legacy_export_XXXX

import fs from 'node:fs';
import path from 'node:path';
import {
  assertSafeTargetRef,
  readJsonStripBom,
  writeJsonNoBom,
} from './lib/migration_utils.mjs';
import { transformLegacySnapshot } from './lib/legacy_transform.mjs';
import { printReconciliationReport, reconcile } from './reconcile_legacy_vs_v4.mjs';

const INSERT_ORDER = [
  { table: 'tenants', onConflict: 'id', ignoreDuplicates: false },
  { table: 'branches', onConflict: 'id', ignoreDuplicates: false },
  { table: 'users', onConflict: 'id', ignoreDuplicates: false },
  { table: 'ledger_accounts', onConflict: 'id', ignoreDuplicates: false },
  { table: 'device_pricing_types', onConflict: 'id', ignoreDuplicates: false },
  { table: 'gaming_devices', onConflict: 'id', ignoreDuplicates: false },
  { table: 'customers', onConflict: 'id', ignoreDuplicates: false },
  { table: 'menu_items', onConflict: 'id', ignoreDuplicates: false },
  { table: 'sessions', onConflict: 'id', ignoreDuplicates: false },
  { table: 'session_orders', onConflict: 'id', ignoreDuplicates: false },
  { table: 'lounge_invoices', onConflict: 'id', ignoreDuplicates: false },
  { table: 'lounge_invoice_items', onConflict: 'id', ignoreDuplicates: false },
  { table: 'customer_ledger', onConflict: 'id', ignoreDuplicates: true },
  { table: 'expenses', onConflict: 'id', ignoreDuplicates: false },
  { table: 'salary_records', onConflict: 'id', ignoreDuplicates: false },
  { table: 'tournaments', onConflict: 'id', ignoreDuplicates: false },
  { table: 'tournament_players', onConflict: 'id', ignoreDuplicates: false },
  { table: 'tournament_matches', onConflict: 'id', ignoreDuplicates: false },
  { table: 'tournament_payments', onConflict: 'id', ignoreDuplicates: true },
  { table: 'journal_entries', onConflict: 'id', ignoreDuplicates: true },
  { table: 'journal_lines', onConflict: 'id', ignoreDuplicates: true },
  { table: 'daily_financial_summaries', onConflict: 'id', ignoreDuplicates: false },
  { table: 'license_controls', onConflict: 'device_serial', ignoreDuplicates: false },
  { table: 'audit_logs', onConflict: 'id', ignoreDuplicates: true },
];

function parseArgs(argv) {
  const args = { dryRun: true, apply: false, localPath: '', exportDir: '', outDir: '', serial: '' };
  for (let i = 2; i < argv.length; i++) {
    if (argv[i] === '--apply') { args.apply = true; args.dryRun = false; }
    else if (argv[i] === '--dry-run') { args.dryRun = true; args.apply = false; }
    else if (argv[i] === '--local' && argv[i + 1]) args.localPath = argv[++i];
    else if (argv[i] === '--export-dir' && argv[i + 1]) args.exportDir = argv[++i];
    else if (argv[i] === '--out' && argv[i + 1]) args.outDir = argv[++i];
    else if (argv[i] === '--serial' && argv[i + 1]) args.serial = argv[++i];
  }
  return args;
}

async function upsertBatched(baseUrl, serviceKey, table, rows, { onConflict, ignoreDuplicates }) {
  if (!rows || rows.length === 0) return;
  const batchSize = 200;
  for (let i = 0; i < rows.length; i += batchSize) {
    const batch = rows.slice(i, i + batchSize);
    const prefer = ignoreDuplicates
      ? 'resolution=ignore-duplicates,return=minimal'
      : 'resolution=merge-duplicates,return=minimal';
    const url = `${baseUrl.replace(/\/$/, '')}/rest/v1/${table}?on_conflict=${encodeURIComponent(onConflict)}`;
    const res = await fetch(url, {
      method: 'POST',
      headers: {
        apikey: serviceKey,
        Authorization: `Bearer ${serviceKey}`,
        'Content-Type': 'application/json',
        Prefer: prefer,
      },
      body: JSON.stringify(batch),
    });
    if (!res.ok) {
      const txt = await res.text();
      throw new Error(`UPSERT_FAILED table=${table} offset=${i} status=${res.status} body=${txt.slice(0, 300)}`);
    }
  }
}

async function uploadLogoToStorage(baseUrl, serviceKey, logoAsset) {
  if (!logoAsset || !logoAsset.localPath || !fs.existsSync(logoAsset.localPath)) return;
  const bytes = fs.readFileSync(logoAsset.localPath);
  const url = `${baseUrl.replace(/\/$/, '')}/storage/v1/object/tenant-media/${logoAsset.objectKey}`;
  const res = await fetch(url, {
    method: 'POST',
    headers: {
      apikey: serviceKey,
      Authorization: `Bearer ${serviceKey}`,
      'Content-Type': logoAsset.mime,
      'x-upsert': 'true',
    },
    body: bytes,
  });
  if (!res.ok) {
    const txt = await res.text();
    throw new Error(`LOGO_UPLOAD_FAILED key=${logoAsset.objectKey} status=${res.status} body=${txt.slice(0, 200)}`);
  }
}

function loadWorkItems(args) {
  const items = [];
  if (args.exportDir) {
    const backupsPath = path.join(args.exportDir, 'cloud_backups.json');
    const subsPath = path.join(args.exportDir, 'subscriptions.json');
    const subs = fs.existsSync(subsPath) ? readJsonStripBom(subsPath) : [];
    const subByMachine = new Map();
    for (const s of subs) {
      const mid = String(s.machine_id || s.device_id || '').trim();
      if (mid) subByMachine.set(mid, s);
    }
    if (fs.existsSync(backupsPath)) {
      const backups = readJsonStripBom(backupsPath);
      for (const b of backups) {
        const mid = String(b.machine_id || b.device_id || b.id || '').trim();
        if (!mid || mid.startsWith('shared_users_')) continue;
        const rawData = typeof b.data === 'string' ? JSON.parse(b.data) : (b.data || b.backup_data || {});
        items.push({
          label: `cloud:${mid}`,
          legacyMachineId: mid,
          masterDeviceSerial: args.serial || `CP-WIN-MIG-${mid.slice(0, 12).toUpperCase()}`,
          subscription: subByMachine.get(mid) || null,
          legacy: rawData,
        });
      }
    }
  }
  if (args.localPath) {
    items.push({
      label: 'local_database',
      legacyMachineId: 'local_snapshot',
      masterDeviceSerial: args.serial || 'CP-WIN-LOCAL-DRYRUN',
      subscription: null,
      legacy: readJsonStripBom(args.localPath),
    });
  }
  return items;
}

async function main() {
  const args = parseArgs(process.argv);
  const items = loadWorkItems(args);
  if (items.length === 0) {
    console.error('Provide --local <database.json> and/or --export-dir <legacy_export_dir>');
    process.exit(1);
  }

  let targetUrl = '';
  let targetKey = '';
  if (args.apply) {
    targetUrl = (process.env.TARGET_SUPABASE_URL || '').trim();
    targetKey = (process.env.TARGET_SUPABASE_SERVICE_ROLE_KEY || '').trim();
    if (!targetUrl || !targetKey) {
      throw new Error('Missing TARGET_SUPABASE_URL or TARGET_SUPABASE_SERVICE_ROLE_KEY for --apply.');
    }
    assertSafeTargetRef(targetUrl);
  }

  const outDir = args.outDir || path.resolve('migration_exports', args.apply ? 'applied' : 'dry_run');
  fs.mkdirSync(outDir, { recursive: true });
  let allPassed = true;

  for (const item of items) {
    const bundle = transformLegacySnapshot({
      legacy: item.legacy,
      legacyMachineId: item.legacyMachineId,
      masterDeviceSerial: item.masterDeviceSerial,
      subscription: item.subscription,
      assetsOutDir: path.join(outDir, 'assets'),
    });

    const report = reconcile(item.legacy, bundle);
    printReconciliationReport(item.label, report);

    const safeLabel = item.label.replace(/[^a-zA-Z0-9_-]/g, '_');
    writeJsonNoBom(path.join(outDir, `${safeLabel}_v4_bundle.json`), bundle);
    writeJsonNoBom(path.join(outDir, `${safeLabel}_reconciliation.json`), report);

    if (!report.ok) {
      allPassed = false;
      console.error(`ABORTING ${item.label}: reconciliation failed!`);
      continue;
    }

    if (args.apply) {
      console.log(`Applying ${item.label} to clean Supabase project...`);
      for (const step of INSERT_ORDER) {
        const rows = bundle.tables[step.table] || [];
        if (rows.length === 0) continue;
        await upsertBatched(targetUrl, targetKey, step.table, rows, step);
        console.log(`  [OK] ${step.table}: ${rows.length} row(s)`);
      }
      if (bundle.meta.logo_asset) {
        await uploadLogoToStorage(targetUrl, targetKey, bundle.meta.logo_asset);
        console.log(`  [OK] storage: ${bundle.meta.logo_asset.objectKey}`);
      }
    }
  }

  if (!allPassed) process.exit(1);
  console.log(args.apply ? 'All tenants imported & reconciled 0.00 EGP!' : `Dry-run complete! Bundles written to ${outDir}`);
}

main().catch((err) => {
  console.error(err.message || err);
  process.exit(1);
});
