# AGENTS.md — Classico Pro v4 Engineering Contract

> **READ THIS FILE FIRST** at the start of EVERY new chat session on `C:\Users\Ayman\Desktop\Classico Pro`.
> This file is the **highest-priority contract** for executing Sprints without hallucination, drift, or cross-project mistakes.

---

## 1. Mandatory Startup Protocol (Run Before ANY Action or Code Edit)

Whenever the user opens a new chat and asks to start or execute any Sprint (e.g., `"ابدأ Sprint 0"`, `"نفذ سبرنت 2"`, `"استكمل"`):

1. **Read in order:**
   - `AGENTS.md` (this file)
   - `docs/PROGRESS.md` (current verified state of every Sprint `0 → 9`)
   - `docs/MASTER_PLAN.md` (architecture, stack, Sprints, UI separation, sync, backup, security)
   - `docs/FEATURE_AUDIT_V3.md` (ONLY the sections relevant to the current Sprint — 100% feature parity & bug fixes from legacy `Classico app`)
2. **Enforce Sequential Sprint Gate:**
   - **Never** execute Sprint `N` unless Sprint `N-1` is explicitly marked `[x] DONE & VERIFIED` in `docs/PROGRESS.md` with recorded Exit Gate command evidence.
   - If Sprint `N-1` is missing/incomplete, **STOP immediately** and report what is still pending.
3. **Confirm Workspace Path:**
   - **ALL new code, docs, configs, and scripts go strictly inside `C:\Users\Ayman\Desktop\Classico Pro`.**
   - **NEVER** modify `C:\Users\Ayman\Desktop\Classico app` (read-only legacy reference) or `C:\Users\Ayman\Desktop\Count Marble` (separate commercial project — read-only pattern reference only).
4. **Emit a 3-line Scope Lock before writing code:**
   - Current Sprint & exact deliverables
   - Single primary skill activated for this phase
   - Exact files to create/edit (nothing outside this Sprint!)

---

## 2. Ironclad Anti-Hallucination & Karpathy Rules

1. **Verify Live APIs Before Coding:** Always check up-to-date package docs via **`Context7`** or **`pub.dev`** before using `flutter_riverpod` (v3!), `drift`, `go_router` (v18+), `window_manager`, `phosphor_flutter`, `data_table_2`, `gamepads`, `win32_gamepad`, or `esc_pos_utils_plus`. **Never guess methods or copy Riverpod v2 `StateNotifier` code from CountMarble!**
2. **Think Before Coding:** Identify edge cases, types, and failure modes first. If an assumption affects money, licensing, security, or UX, stop and ask.
3. **Simplest Solution First:** Minimal abstractions, zero speculative features, zero bloat.
4. **Single Source of Truth:**
   - Every feature must trace to `docs/MASTER_PLAN.md` or `docs/FEATURE_AUDIT_V3.md`.
   - Local `Drift` schema and cloud `supabase/migrations/` table/column names MUST match **1:1**.
   - **No `cp_` prefixes** anywhere in the greenfield schema.
5. **Strict Sprint Boundary:** Touch ONLY files belonging to the current Sprint. Do not refactor unrelated modules or skip ahead.
6. **Zero Placeholders / Zero Fakes:**
   - No stub buttons with fake toasts (like legacy `printStatement`).
   - No simulated hardware telemetry presented as real (like legacy fake battery voltage/SOIC).
   - No empty `catch (_) {}` blocks swallowing errors.
   - No leftover `TODO` stubs marked "done".
7. **Hard File-Size Ceiling:** **`≤ 400 lines` per non-generated source file** (start splitting at `350` lines using `safe-modular-refactor`). Generated `*.g.dart` files are exempt.
8. **Evidence Before Claims:** Never claim a Sprint or task is done until you actually run the Exit Gate commands and inspect their passing output.
9. **No Secrets / No Hardcoded Credentials:** Never hardcode `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `service_role`, `PORTAL_ADMIN_SECRET`, `github-token`, or Ed25519 private keys in Dart/JS/Git. Use `--dart-define`, `.env` (gitignored), and GitHub Secrets only. `keygen_portal/` MUST stay in `.gitignore`.

---

## 3. Critical Project & Tool Isolation Guards (10 Forbidden Conflicts)

| # | Forbidden Conflict | Mandatory Rule |
| :---: | :--- | :--- |
| 1 | **`supabase_mcp` account mismatch** | The connected `supabase_mcp` belongs to **`CountMarble` (`tzhxoutkaaeluewrazri`) — NOT Classico!** **NEVER** run `apply_migration`, `execute_sql`, `deploy_edge_function`, or any mutation on `supabase_mcp` for `Classico Pro`! All Classico Pro SQL lives in `supabase/migrations/` and is deployed ONLY via **`supabase CLI`** linked explicitly to the brand-new Classico project ref in Sprint 9. |
| 2 | `drift` + `sqflite` | **`drift` + `sqlite3_flutter_libs` ONLY.** Never add `sqflite` or `sqflite_common_ffi`. |
| 3 | Multiple thermal printer wrappers | **`pdf` + `printing` + `esc_pos_utils_plus`** (with our own lightweight monochrome rasterizer) ONLY. Do NOT add `srag_printer` or `unified_esc_pos_printer`. |
| 4 | Multiple `build_runner` codegens | **`drift_dev` ONLY.** Keep `flutter_riverpod` v3 and `go_router` manual to avoid `analyzer` conflicts. |
| 5 | Riverpod v2 `StateNotifier` copy-paste | Use **`Notifier` / `AsyncNotifier`** (Riverpod v3) verified via `Context7`. |
| 6 | `flutter_image_compress` on Windows | Use **`image` inside `Isolate.run`** cross-platform (only consider `flutter_image_compress` on Android if native WebP encode is strictly required). |
| 7 | Mixing UI kits or icon packs | **`Material 3` + `phosphor_flutter` (`Duotone`/`Fill`/`Regular`, MIT) + `flutter_svg` ONLY.** No `fluent_ui`, `getx`, `bloc`, `lottie`, `font_awesome`, `ionicons`, or raw OS emojis for UI chrome. |
| 8 | Shared Desktop & Mobile UI layouts | **0% shared layout code!** Keep `lib/presentation/desktop/` (Command Center, `data_table_2`, matching `docs/assets/devices_reference.jpg`) and `lib/presentation/mobile/` (touch cards ≥48dp, bottom nav, bottom sheets) completely separate. Share 100% of `core/`, `domain/`, `data/`, and `controllers/`. |
| 9 | Overlapping skills | **1 primary skill per phase** (see `docs/MASTER_PLAN.md` Sprint table). Use `web-design-guidelines` ONLY for `public_tournament_web/` (Vue 3 + Vite), and `flutter-crossplatform-rtl` ONLY for Flutter. |
| 10 | Duplicate static/security loops | Run fast **`flutter analyze`** after edits; run **`SonarQube`** deep security/secret checks at **`Sprint 2`, `Sprint 4`, and `Sprint 8`** Exit Gates only. |

---

## 4. Mandatory Non-Negotiable Architecture Rules

- **Product type:** `Vertical POS + Light ERP` (fast cashier UX + double-entry ledger + gram/ml/pcs BOM inventory).
- **Target Repo:** **`Classico-Pro-v4`** (leave legacy `Classico-Pro` untouched).
- **Money & Quantities:** Store money as **integer piasters (`int` / `BIGINT`, ×100)** — never raw `double`! Store raw ingredient quantities in base units (`g`, `ml`, `pcs`) as exact `NUMERIC(14,4)` (or scaled ints).
- **Room Time Formula (100% parity with legacy):** `usedSeconds = floor((nowUtc - startTimeUtc)/1000)`, `timeCostPiasters = ((usedSeconds * hourRatePiasters) + 1800) ~/ 3600`. Prepaid low warning `< 300s`. Lock `hourRate` & `prepaid` while running. Dynamic `device_pricing_types` (`PS4 Single/Multi`, `PS5 Single/Multi`, + custom) dropdown directly above `سعر الساعة`.
- **Transfers & Credit Customers:** Full bidirectional `InvoiceTransferService` (`room ↔ room ↔ lounge ↔ credit customer`). Unified `customers` table (never split `clientsDir`/`customers`). Mandatory `processed_by_user_id`. Reversal-only deletes/voids (never mutate closed ledger/stock rows!).
- **Tenant Tree Isolation (5 Layers):** Server-signed JWT (`tenant_id`/`device_id`/`role` via `device-exchange-token`, NO spoofable `x-machine-id`!) · strict `RLS` (zero `USING (TRUE)`) · server-side RBAC in Postgres RPCs · private Realtime broadcast channels (`tenant:<tenant_id>`) · isolated Storage (`tenants/<tenant_id>/...`) + mandatory local wipe on unlink.
- **Licensing:** Independent `Classico Pro` Ed25519 keypair mirroring `CountMarble` (`CP-WIN/AND-...`, `CP1.<payload>.<sig>`, local gitignored `keygen_portal/ClassicoPro_Keygen_Local.html`, `portal-replace-serial`, consent-based `device_link_requests`).
- **Performance & Budget:** Keyset cursor pagination, `daily_financial_summaries` rollup, SQLite `WAL`, `Isolate.run` for PDF/Excel/compression, single shared 1s timer + per-device `ValueNotifier`, WebP media (zero Base64 in DB), compressed `.cbk.gz` GFS backups, `SmartCacheCleaner`, and `SyncQueueEngine` (outbox + coalescing + causal order + batched RPC + dead-letter queue).
- **Public Tournament Web:** Vue 3 + Vite in `public_tournament_web/` on GitHub Pages using `public_slug` (never exposing `machine_id`/`tenant_id`).
- **Theme & RTL:** Local `Cairo` font + `tabularFigures()` + `textScaler` (`80%–120%`) + `EdgeInsetsDirectional`/`AlignmentDirectional` + complete Dark (`#0B1120`) and Light (`#F1F5F9`) high-contrast support (`AppTokens`, zero hardcoded `Colors.white`/`Colors.black`). Keep gamepad visualizer `LTR`. B&W crisp print PDF/thermal vs Dark-Gold shareable PNG cards.

---

## 5. Mandatory Sprint Closeout Protocol (Before Ending Any Sprint Chat!)

Before telling the user a Sprint is finished:
1. Run and verify **every** Exit Gate command for that Sprint (`flutter analyze`, `flutter test`, `dart run tool/check_line_limits.dart`, plus any Sprint-specific test/build/SonarQube check).
2. Review all modified files: verify **0 files > 400 lines**, **0 secrets**, **0 placeholders**, **0 dead code**.
3. Update **`docs/PROGRESS.md`**:
   - Change Sprint status from `[ ] PENDING` (or `[~] IN PROGRESS`) to **`[x] DONE & VERIFIED`**.
   - Record **Date**, **Key Files Created/Modified**, **Exact Verification Command Outputs** (pass counts, 0 errors/warnings), **Fixed Legacy Bugs**, and **Handoff Notes / Next Sprint Prerequisites**.
   - Update the **Current Status Banner** at the top of `docs/PROGRESS.md` to point to `Sprint N+1`.
4. Commit cleanly (if git is initialized and user approves commits; never force-push or commit `.env`/`keygen_portal/`/`github-token.txt`).
5. Give the user a short summary + the **exact 1-line starter prompt** for the next fresh chat from `docs/SPRINT_PROMPTS.md`.
