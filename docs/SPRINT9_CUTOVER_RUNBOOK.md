# Classico Pro v4 — Sprint 9 Safe Cutover & Launch Runbook

> **Ironclad Safety Rule:** NEVER delete legacy Supabase project `qhlxmdbvvqelgbyzpugt` until Steps 1 → 6 below are 100% verified and approved by the owner.
> **Account Isolation Rule:** NEVER touch CountMarble project `tzhxoutkaaeluewrazri`. Both `deploy_clean_supabase.ps1` and `import_to_clean_supabase.mjs` hard-block both refs!

---

## Step 1 — Complete Legacy Backup Export (BEFORE ANY DELETION!)

Export all 4 legacy Supabase tables + local `database.json` into gitignored `migration_exports/`:

```powershell
$env:LEGACY_SUPABASE_URL = "https://qhlxmdbvvqelgbyzpugt.supabase.co"
$env:LEGACY_SUPABASE_SERVICE_ROLE_KEY = "<LEGACY_SERVICE_ROLE_KEY>"
node scripts/export_legacy_classico.mjs --local "C:\Users\Ayman\Desktop\Classico app\database.json"
```

Verify `export_manifest.json` SHA-256 checksums and copy an encrypted offline archive outside the repository.

---

## Step 2 — Create Brand-New Clean Supabase Project (Classico Account ONLY)

1. In Supabase Dashboard under the **Classico** account (NOT CountMarble!), create a new project.
2. Copy the new `PROJECT_REF`, `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SERVICE_ROLE_KEY`, and `JWT_SECRET`.
3. Preview deployment safely (dry-run):
   ```powershell
   .\scripts\deploy_clean_supabase.ps1 -ProjectRef "<NEW_CLASSICO_PROJECT_REF>" -DryRun
   ```
4. Deploy migrations `0001..0007` + Edge Functions (`device-exchange-token`, `portal-replace-serial`, `portal-admin`):
   ```powershell
   .\scripts\deploy_clean_supabase.ps1 -ProjectRef "<NEW_CLASSICO_PROJECT_REF>"
   ```
5. Set Edge Function secrets via `supabase secrets set` (never commit `.env`!):
   ```powershell
   supabase secrets set `
     CLASSICO_ED25519_PUBLIC_KEY_HEX="bd5c3b8a6169227a60d82caaed1db59e95cba3a63836a56c5969182b8e29c577" `
     DEVICE_JWT_SECRET="<NEW_JWT_SECRET>" `
     PORTAL_ADMIN_SECRET="<NEW_LONG_RANDOM_ADMIN_SECRET>"
   ```

---

## Step 3 — Dry-Run Transform & Exact `0.00 EGP` Reconciliation

```powershell
node scripts/import_to_clean_supabase.mjs --dry-run --export-dir "migration_exports\<EXPORT_DIR>"
```

**Mandatory Gate:** Every subscriber MUST print:
- `RESULT: PASS (0.00 EGP discrepancy!)`
- `plaintext_password_users = 0`
- `base64_in_db = 0`
- `unbalanced_journal_entries = 0`

### Verified Local `database.json` Findings (2026-12-30)
- `4` gaming devices, ALL `4` currently `running` (`175.00 EGP` open orders)
- `156` menu items (`7,465.00 EGP` price sum)
- `260` closed sessions (`853,196.38 EGP`, incl. `4` extreme legacy sessions >24h preserved verbatim & flagged)
- `4` open lounge invoices (`150.00 EGP`) + `309` closed lounge invoices (`13,860.00 EGP`)
- `11` active customers (`3,600.00 EGP` debt − `1,895.00 EGP` payment = **`1,705.00 EGP` net remaining**)
  - Deduplicated **`4` repeated archived payments** (`1,040.00 EGP`) + **`35` repeated archived debts** (`1,820.00 EGP`)
- `86` unique expenses (**`16,690.00 EGP`**; deduplicated `1` repeated open/archived expense `130.00 EGP` with same `id: 1791489335100`)
- `29` salary records (`13,650.00 EGP`; synthesized `3` inactive archived user rows for deleted legacy employee names)
- `6` users hashed with `pbkdf2_sha256$120000$...` (0 plaintext passwords)
- Legacy Base64 `appLogo` (JPEG magic bytes inside mislabeled PNG data URL) extracted cleanly outside DB

---

## Step 4 — Apply Idempotent Import to Clean Supabase

```powershell
$env:TARGET_SUPABASE_URL = "https://<NEW_CLASSICO_PROJECT_REF>.supabase.co"
$env:TARGET_SUPABASE_SERVICE_ROLE_KEY = "<NEW_SERVICE_ROLE_KEY>"
node scripts/import_to_clean_supabase.mjs --apply --export-dir "migration_exports\<EXPORT_DIR>"
```

Re-running `--apply` is **100% idempotent** (deterministic UUIDs + `ignore-duplicates` on append-only ledgers).

---

## Step 5 — Issue Fresh `CP1` Keys & Verify Live `EXE` + `APK` Sync

1. Open local gitignored `keygen_portal/ClassicoPro_Keygen_Local.html`.
2. Generate fresh `CP1.<payload>.<sig>` keys for each of the **3 active subscribers** preserving remaining days and `max_devices`.
3. Activate on Windows `.exe` + Android `.apk`, verify live Realtime `tenant:<tenant_id>` sync, login with migrated PBKDF2 password, and verify customer statement PDF & Archive totals match `0.00 EGP`.

---

## Step 6 — Release `v1.0.0` & Decommission Legacy Project

1. Configure GitHub Secrets on `Classico-Pro-v4`: `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`.
2. Push tag `v1.0.0` to trigger `.github/workflows/release.yml` (signed Windows EXE installer + signed split-ABI Android APKs + `latest.json`).
3. Confirm all 3 subscribers are running smoothly on `Classico Pro v4`.
4. **ONLY THEN** archive the final dump off-machine and delete legacy `qhlxmdbvvqelgbyzpugt`.
