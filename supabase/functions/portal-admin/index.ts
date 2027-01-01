// Supabase Edge Function: portal-admin (Hardened)
// Manages `license_controls` & `linked_device_grants` securely via
// `x-admin-secret` (timing-safe SHA-256 compare). Syncs `tenants.max_devices`
// and `tenants.license_status`, validates dates strictly, and prevents
// cross-tenant stealing of active linked devices.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import {
  computeRemainingDays,
  corsHeaders,
  jsonResponse,
  normalizeSerial,
  parseStrictExpiryUtc,
  safeErrorMessage,
  timingSafeEqual,
} from "../_shared/crypto.ts";

function defaultPermissionsForRole(role: string): Record<string, unknown> {
  const all = [
    "monitoring", "lounge", "customers", "expenses", "menu", "gamepad",
    "archive", "archive_devices", "archive_lounge", "archive_customers",
    "archive_expenses", "archive_salaries", "archive_tournaments", "archive_global",
    "settings", "settings_staff", "settings_salaries", "settings_journal",
    "settings_reports", "settings_analytics", "settings_activity",
    "settings_identity", "settings_system", "settings_subscription",
  ];
  const modules: Record<string, { level: string; view: boolean; edit: boolean }> = {};
  for (const key of all) {
    let level = "hidden";
    if (role === "admin" || role === "manager") {
      level = key === "settings_subscription" ? "view" : "full";
    } else if (role === "cashier") {
      if (["monitoring", "lounge", "customers", "gamepad"].includes(key)) level = "full";
      else if (["expenses", "menu"].includes(key)) level = "view";
    } else if (role === "waiter") {
      if (["monitoring", "lounge"].includes(key)) level = "full";
      else if (key === "menu") level = "view";
    } else if (role === "viewer") {
      if (["monitoring", "lounge", "customers", "expenses", "archive", "menu", "gamepad"].includes(key)) {
        level = "view";
      }
    }
    modules[key] = { level, view: level !== "hidden", edit: level === "full" };
  }
  return { schema_version: 2, modules };
}

function decorateControl(row: Record<string, unknown>, serverNow: Date) {
  const base = parseStrictExpiryUtc(row.base_expires_at as string | null);
  const override = parseStrictExpiryUtc(row.override_expires_at as string | null);
  const adjDays = Number.isFinite(Number(row.adjust_days)) ? Math.trunc(Number(row.adjust_days)) : 0;
  const anchor = override ?? base;
  const effective = anchor ? new Date(anchor.getTime() + adjDays * 86_400_000) : null;
  return {
    ...row,
    effective_expires_at: effective?.toISOString() ?? null,
    remaining_days: computeRemainingDays(effective, serverNow),
  };
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders(true) });
  if (req.method !== "POST") return jsonResponse({ error: "Method not allowed" }, 405, true);

  const expectedSecret = (Deno.env.get("PORTAL_ADMIN_SECRET") ?? "").trim();
  if (!expectedSecret) return jsonResponse({ error: "PORTAL_ADMIN_SECRET is not configured." }, 500, true);
  const providedSecret = (req.headers.get("x-admin-secret") ?? "").trim();
  if (!providedSecret || !(await timingSafeEqual(providedSecret, expectedSecret))) {
    return jsonResponse({ error: "Unauthorized." }, 401, true);
  }

  let body: Record<string, unknown>;
  try {
    const parsed = await req.json();
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
      return jsonResponse({ error: "Invalid JSON payload." }, 400, true);
    }
    body = parsed as Record<string, unknown>;
  } catch {
    return jsonResponse({ error: "Invalid JSON payload." }, 400, true);
  }

  const supabaseUrl = (Deno.env.get("SUPABASE_URL") ?? "").trim();
  const serviceKey = (Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "").trim();
  if (!supabaseUrl || !serviceKey) {
    return jsonResponse({ error: "Supabase service credentials unavailable." }, 500, true);
  }
  const admin = createClient(supabaseUrl, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const action = String(body.action ?? "").trim();
  const serverNow = new Date();
  const serverNowIso = serverNow.toISOString();

  if (action === "list_controls") {
    const query = String(body.search ?? "").trim();
    let reqBuilder = admin
      .from("license_controls")
      .select("device_serial, tenant_id, business_name, status, base_expires_at, override_expires_at, adjust_days, max_devices, reason, updated_at")
      .order("updated_at", { ascending: false })
      .limit(200);
    if (query) {
      const safe = query.replace(/[,%().*\\]/g, "");
      if (safe) reqBuilder = reqBuilder.or(`device_serial.ilike.%${safe}%,business_name.ilike.%${safe}%`);
    }
    const { data, error } = await reqBuilder;
    if (error) return jsonResponse({ error: safeErrorMessage(error.message, "Query failed.") }, 400, true);
    const controls = (data ?? []) as Array<Record<string, unknown>>;
    const masterSerials = controls
      .map((r) => String(r.device_serial ?? "").trim())
      .filter((s) => s.length > 0);
    const linkedByMaster = new Map<string, Array<Record<string, unknown>>>();
    if (masterSerials.length > 0) {
      const { data: grants } = await admin
        .from("linked_device_grants")
        .select("master_serial, employee_serial, employee_name, platform, role, is_active, updated_at")
        .in("master_serial", masterSerials)
        .eq("is_active", true)
        .order("updated_at", { ascending: false });
      for (const g of (grants ?? []) as Array<Record<string, unknown>>) {
        const ms = String(g.master_serial ?? "").trim();
        if (!ms) continue;
        const list = linkedByMaster.get(ms) ?? [];
        list.push(g);
        linkedByMaster.set(ms, list);
      }
    }
    return jsonResponse({
      server_now_utc: serverNowIso,
      controls: controls.map((r) => ({
        ...decorateControl(r, serverNow),
        linked_devices: linkedByMaster.get(String(r.device_serial ?? "").trim()) ?? [],
      })),
    }, 200, true);
  }

  if (action === "upsert_control") {
    const serial = normalizeSerial(body.device_serial);
    if (serial.length < 8) return jsonResponse({ error: "Invalid device_serial." }, 400, true);

    const { data: existing } = await admin
      .from("license_controls")
      .select("tenant_id, business_name, status, base_expires_at, override_expires_at, adjust_days, max_devices, reason")
      .eq("device_serial", serial)
      .maybeSingle();

    const status = String(body.status ?? existing?.status ?? "active");
    if (!["active", "suspended", "revoked"].includes(status)) {
      return jsonResponse({ error: "Invalid status." }, 400, true);
    }

    const rawMax = body.max_devices ?? existing?.max_devices ?? 10;
    const parsedMax = Number(rawMax);
    if (!Number.isFinite(parsedMax)) return jsonResponse({ error: "Invalid max_devices." }, 400, true);
    const maxDev = Math.min(50, Math.max(1, Math.trunc(parsedMax)));

    const rawAdj = body.adjust_days ?? existing?.adjust_days ?? 0;
    const parsedAdj = Number(rawAdj);
    if (!Number.isFinite(parsedAdj)) return jsonResponse({ error: "Invalid adjust_days." }, 400, true);
    const adjustDays = Math.min(3650, Math.max(-3650, Math.trunc(parsedAdj)));

    const hasBase = Object.prototype.hasOwnProperty.call(body, "base_expires_at");
    const hasOverride = Object.prototype.hasOwnProperty.call(body, "override_expires_at");
    const baseDt = hasBase
      ? (body.base_expires_at ? parseStrictExpiryUtc(String(body.base_expires_at)) : null)
      : parseStrictExpiryUtc(existing?.base_expires_at ?? null);
    const overrideDt = hasOverride
      ? (body.override_expires_at ? parseStrictExpiryUtc(String(body.override_expires_at)) : null)
      : parseStrictExpiryUtc(existing?.override_expires_at ?? null);
    if ((hasBase && body.base_expires_at && !baseDt) || (hasOverride && body.override_expires_at && !overrideDt)) {
      return jsonResponse({ error: "Invalid expiry date format." }, 400, true);
    }

    const payload = {
      device_serial: serial,
      business_name: body.business_name !== undefined ? String(body.business_name).trim() : (existing?.business_name ?? ""),
      status,
      base_expires_at: baseDt?.toISOString() ?? null,
      override_expires_at: overrideDt?.toISOString() ?? null,
      adjust_days: adjustDays,
      max_devices: maxDev,
      reason: body.reason !== undefined ? (body.reason ? String(body.reason).trim() : null) : (existing?.reason ?? null),
      updated_at: serverNowIso,
    };

    const { data, error } = await admin
      .from("license_controls")
      .upsert(payload, { onConflict: "device_serial" })
      .select()
      .single();
    if (error || !data) return jsonResponse({ error: safeErrorMessage(error?.message, "Upsert failed.") }, 400, true);

    // Keep tenants table strictly in sync with portal control changes (fixes S2-H2).
    if (data.tenant_id) {
      await admin
        .from("tenants")
        .update({ max_devices: maxDev, license_status: status, updated_at: serverNowIso })
        .eq("id", data.tenant_id);
    }

    return jsonResponse({
      ok: true,
      server_now_utc: serverNowIso,
      control: decorateControl(data as Record<string, unknown>, serverNow),
    }, 200, true);
  }

  if (action === "add_linked_device") {
    const masterSerial = normalizeSerial(body.master_serial);
    const employeeSerial = normalizeSerial(body.employee_serial);
    if (masterSerial.length < 8 || employeeSerial.length < 8 || masterSerial === employeeSerial) {
      return jsonResponse({ error: "Invalid master/employee serials." }, 400, true);
    }
    const { data: tenant } = await admin
      .from("tenants")
      .select("id")
      .eq("master_device_serial", masterSerial)
      .is("deleted_at", null)
      .maybeSingle();
    if (!tenant) return jsonResponse({ error: "Master tenant not found." }, 404, true);

    // Block stealing an actively linked device from another tenant (fixes S2-H3).
    const { data: existingGrant } = await admin
      .from("linked_device_grants")
      .select("tenant_id, is_active")
      .eq("employee_serial", employeeSerial)
      .maybeSingle();
    if (existingGrant?.is_active && existingGrant.tenant_id !== tenant.id) {
      return jsonResponse({ error: "DEVICE_ALREADY_LINKED_TO_OTHER_TENANT" }, 409, true);
    }

    const rawRole = String(body.role ?? "cashier");
    const role = ["admin", "manager", "cashier", "waiter", "viewer"].includes(rawRole) ? rawRole : "cashier";
    const rawPlatform = String(body.platform ?? "android");
    const platform = ["windows", "android", "macos", "linux"].includes(rawPlatform) ? rawPlatform : "android";
    const label = String(body.employee_name ?? "موظف").trim() || "موظف";
    const hasCustomPerms =
      typeof body.permissions_json === "object" &&
      body.permissions_json !== null &&
      Object.keys(body.permissions_json as Record<string, unknown>).length > 0;
    const perms = hasCustomPerms
      ? (body.permissions_json as Record<string, unknown>)
      : defaultPermissionsForRole(role);

    // If reassigning a previously revoked grant from a different tenant, clear bound key & old tenant_devices!
    if (existingGrant && existingGrant.tenant_id !== tenant.id) {
      await admin
        .from("tenant_devices")
        .update({ is_active: false, bound_public_key: null, deleted_at: serverNowIso, updated_at: serverNowIso })
        .eq("tenant_id", existingGrant.tenant_id)
        .eq("device_serial", employeeSerial);
    }

    const { error: grantErr } = await admin.from("linked_device_grants").upsert(
      {
        employee_serial: employeeSerial,
        master_serial: masterSerial,
        tenant_id: tenant.id,
        bound_public_key: existingGrant && existingGrant.tenant_id !== tenant.id ? null : undefined,
        employee_name: label,
        platform,
        role,
        is_active: true,
        permissions_json: perms,
        updated_at: serverNowIso,
      },
      { onConflict: "employee_serial" },
    );
    if (grantErr) return jsonResponse({ error: safeErrorMessage(grantErr.message, "Grant failed.") }, 400, true);

    const { error: devErr } = await admin.from("tenant_devices").upsert(
      {
        tenant_id: tenant.id,
        device_serial: employeeSerial,
        device_label: label,
        platform,
        role,
        is_master: false,
        is_active: true,
        permissions_json: perms,
        deleted_at: null,
        updated_at: serverNowIso,
      },
      { onConflict: "tenant_id,device_serial" },
    );
    if (devErr) return jsonResponse({ error: safeErrorMessage(devErr.message, "Device upsert failed.") }, 400, true);

    return jsonResponse({ ok: true, tenant_id: tenant.id, employee_serial: employeeSerial, server_now_utc: serverNowIso }, 200, true);
  }

  if (action === "revoke_linked_device") {
    const employeeSerial = normalizeSerial(body.employee_serial);
    if (employeeSerial.length < 8) return jsonResponse({ error: "Invalid employee_serial." }, 400, true);
    const { error: gErr } = await admin
      .from("linked_device_grants")
      .update({ is_active: false, bound_public_key: null, updated_at: serverNowIso })
      .eq("employee_serial", employeeSerial);
    if (gErr) return jsonResponse({ error: safeErrorMessage(gErr.message, "Revoke failed.") }, 400, true);
    const { error: dErr } = await admin
      .from("tenant_devices")
      .update({ is_active: false, bound_public_key: null, deleted_at: serverNowIso, updated_at: serverNowIso })
      .eq("device_serial", employeeSerial)
      .eq("is_master", false);
    if (dErr) return jsonResponse({ error: safeErrorMessage(dErr.message, "Device update failed.") }, 400, true);
    return jsonResponse({ ok: true, server_now_utc: serverNowIso }, 200, true);
  }

  if (action === "delete_control") {
    const serial = normalizeSerial(body.device_serial);
    const confirmSerial = normalizeSerial(body.confirm_serial);
    if (serial.length < 8 || confirmSerial !== serial) {
      return jsonResponse({ error: "CONFIRM_SERIAL_MISMATCH" }, 400, true);
    }
    const { data: existing, error: existErr } = await admin
      .from("license_controls")
      .select("device_serial, tenant_id")
      .eq("device_serial", serial)
      .maybeSingle();
    if (existErr) {
      return jsonResponse({ error: safeErrorMessage(existErr.message, "Lookup failed.") }, 500, true);
    }
    if (!existing) {
      return jsonResponse({ error: "Subscription control not found." }, 404, true);
    }
    // 1. Revoke tenant & deactivate devices first so they cannot keep syncing
    //    if a later step fails transiently.
    if (existing.tenant_id) {
      const { error: tErr } = await admin
        .from("tenants")
        .update({ license_status: "revoked", updated_at: serverNowIso })
        .eq("id", existing.tenant_id);
      if (tErr) {
        return jsonResponse({ error: safeErrorMessage(tErr.message, "Tenant revoke failed.") }, 500, true);
      }
      const { error: tdErr } = await admin
        .from("tenant_devices")
        .update({ is_active: false, bound_public_key: null, updated_at: serverNowIso })
        .eq("tenant_id", existing.tenant_id);
      if (tdErr) {
        return jsonResponse({ error: safeErrorMessage(tdErr.message, "Device deactivation failed.") }, 500, true);
      }
    }
    // 2. Remove subordinate grants linked to this master serial.
    const { error: grantErr } = await admin
      .from("linked_device_grants")
      .delete()
      .eq("master_serial", serial);
    if (grantErr) {
      return jsonResponse({ error: safeErrorMessage(grantErr.message, "Grant cleanup failed.") }, 500, true);
    }
    // 3. Delete the control record from license_controls permanently.
    const { error: delErr } = await admin
      .from("license_controls")
      .delete()
      .eq("device_serial", serial);
    if (delErr) {
      return jsonResponse({ error: safeErrorMessage(delErr.message, "Delete failed.") }, 400, true);
    }
    return jsonResponse({ ok: true, deleted_serial: serial, server_now_utc: serverNowIso }, 200, true);
  }

  return jsonResponse({ error: "Unsupported action." }, 400, true);
});
