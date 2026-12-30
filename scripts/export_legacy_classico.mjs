// Classico Pro v4 — Sprint 9 Step 1: Complete Legacy Backup Export
// Exports ALL data from legacy Classico v3 Supabase (`qhlxmdbvvqelgbyzpugt`)
// and/or local `database.json` BEFORE any migration or deletion!
//
// Usage:
//   # Cloud + local export (requires env vars outside Git!):
//   $env:LEGACY_SUPABASE_URL="https://qhlxmdbvvqelgbyzpugt.supabase.co"
//   $env:LEGACY_SUPABASE_SERVICE_ROLE_KEY="..."
//   node scripts/export_legacy_classico.mjs --local "C:\Users\Ayman\Desktop\Classico app\database.json"
//
//   # Local-only dry-run snapshot:
//   node scripts/export_legacy_classico.mjs --local-only --local "C:\Users\Ayman\Desktop\Classico app\database.json"
//
// Security: NEVER writes secrets; saves strictly to gitignored `migration_exports/`.

import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { readJsonStripBom, writeJsonNoBom } from './lib/migration_utils.mjs';

const COUNTMARBLE_REF = 'tzhxoutkaaeluewrazri';
const LEGACY_TABLES = [
  'subscriptions',
  'cloud_backups',
  'subscription_keys',
  'subscription_logs',
  'profiles',
  'devices',
  'payment_requests',
];

function parseArgs(argv) {
  const args = { localOnly: false, localPath: '', outDir: '' };
  for (let i = 2; i < argv.length; i++) {
    if (argv[i] === '--local-only') args.localOnly = true;
    else if (argv[i] === '--local' && argv[i + 1]) args.localPath = argv[++i];
    else if (argv[i] === '--out' && argv[i + 1]) args.outDir = argv[++i];
  }
  return args;
}

async function fetchAllRows(baseUrl, serviceKey, table) {
  const rows = [];
  const pageSize = 500;
  let offset = 0;
  while (true) {
    const url = `${baseUrl.replace(/\/$/, '')}/rest/v1/${table}?select=*&limit=${pageSize}&offset=${offset}`;
    const res = await fetch(url, {
      headers: {
        apikey: serviceKey,
        Authorization: `Bearer ${serviceKey}`,
        Accept: 'application/json',
      },
    });
    if (!res.ok) {
      const txt = await res.text();
      throw new Error(`EXPORT_FAILED table=${table} status=${res.status} body=${txt.slice(0, 200)}`);
    }
    const page = await res.json();
    if (!Array.isArray(page) || page.length === 0) break;
    rows.push(...page);
    if (page.length < pageSize) break;
    offset += pageSize;
  }
  return rows;
}

async function main() {
  const args = parseArgs(process.argv);
  const stamp = new Date().toISOString().replace(/[:.]/g, '-');
  const outDir = args.outDir || path.resolve('migration_exports', `legacy_export_${stamp}`);
  fs.mkdirSync(outDir, { recursive: true });

  const manifest = {
    exported_at_utc: new Date().toISOString(),
    mode: args.localOnly ? 'local-only' : 'cloud-and-local',
    files: {},
  };

  if (!args.localOnly) {
    const url = (process.env.LEGACY_SUPABASE_URL || '').trim();
    const key = (process.env.LEGACY_SUPABASE_SERVICE_ROLE_KEY || '').trim();
    if (!url || !key) {
      console.error('Missing LEGACY_SUPABASE_URL or LEGACY_SUPABASE_SERVICE_ROLE_KEY env vars.');
      console.error('Pass --local-only for offline database.json dry-run export.');
      process.exit(1);
    }
    if (url.toLowerCase().includes(COUNTMARBLE_REF)) {
      throw new Error('ISOLATION_GUARD_BLOCKED: Refusing to export CountMarble project!');
    }

    for (const table of LEGACY_TABLES) {
      console.log(`Exporting legacy table: ${table}...`);
      const rows = await fetchAllRows(url, key, table);
      const outPath = path.join(outDir, `${table}.json`);
      writeJsonNoBom(outPath, rows);
      const hash = crypto.createHash('sha256').update(fs.readFileSync(outPath)).digest('hex');
      manifest.files[table] = { rows: rows.length, sha256: hash };
      console.log(`  -> ${rows.length} row(s), sha256=${hash.slice(0, 12)}...`);
    }
  }

  if (args.localPath) {
    if (!fs.existsSync(args.localPath)) {
      throw new Error(`Local database.json not found: ${args.localPath}`);
    }
    const localData = readJsonStripBom(args.localPath);
    const outPath = path.join(outDir, 'local_database.json');
    writeJsonNoBom(outPath, localData);
    const hash = crypto.createHash('sha256').update(fs.readFileSync(outPath)).digest('hex');
    manifest.files.local_database = {
      keys: Object.keys(localData).length,
      sha256: hash,
    };
    console.log(`Copied local database.json -> ${outPath} (sha256=${hash.slice(0, 12)}...)`);
  }

  writeJsonNoBom(path.join(outDir, 'export_manifest.json'), manifest);
  console.log(`\nExport complete! Saved safely inside gitignored dir:\n  ${outDir}`);
  console.log('NOTE: Verify SHA-256 manifest and store an encrypted offline backup BEFORE deleting legacy Supabase!');
}

main().catch((err) => {
  console.error(err.message || err);
  process.exit(1);
});
