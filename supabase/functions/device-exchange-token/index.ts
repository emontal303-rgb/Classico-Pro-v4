// Supabase Edge Function: device-exchange-token (Hardened)
// Issues short-lived (15 min) HS256 JWTs with `app_metadata` claims,
// authoritative `server_now_utc`, canonical `effective_expires_at`, and
// `remaining_days` so Portal, DB, and App ALWAYS match to the exact second.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import {
  base64UrlDecode,
  computeRemainingDays,
  corsHeaders,
  isTimestampFresh,
  jsonResponse,
  normalizeSerial,
  parseStrictExpiryUtc,
  safeErrorMessage,
  verifyEd25519Raw,
} from "../_shared/crypto.ts";
import {
  type ControlRow,
  computeEffectiveExpiry,
  handleExchangeLinked,
  mintToken,
} from "../_shared/exchange_linked.ts";
import {
  handleLinkHandshakeAction,
  verifyDeviceProof,
} from "../_shared/link_handshake.ts";

type LicensePayload = {
  hw?: string;
  co?: string;
  exp?: string;
  max_dev?: number;
};

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders(false) });
  if (req.method !== "POST") return jsonResponse({ error: "Method not allowed" }, 405);

  const supabaseUrl = (Deno.env.get("SUPABASE_URL") ?? "").trim();
  const serviceKey = (Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "").trim();
  const jwtSecret = (Deno.env.get("DEVICE_JWT_SECRET") ?? Deno.env.get("SUPABASE_JWT_SECRET") ?? "").trim();
  const ed25519PubHex = (Deno.env.get("CLASSICO_ED25519_PUBLIC_KEY_HEX") ?? "").trim();
  if (!supabaseUrl || !serviceKey || !jwtSecret || ed25519PubHex.length !== 64) {
    return jsonResponse({ error: "Server configuration incomplete." }, 500);
  }

  let body: Record<string, unknown>;
  try {
    const parsed = await req.json();
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
      return jsonResponse({ error: "Invalid JSON payload." }, 400);
    }
    body = parsed as Record<string, unknown>;
  } catch {
    return jsonResponse({ error: "Invalid JSON payload." }, 400);
  }

  const action = String(body.action ?? "").trim();
  const deviceSerial = normalizeSerial(body.device_serial);
  if (deviceSerial.length < 8) return jsonResponse({ error: "Invalid device_serial." }, 400);

  const admin = createClient(supabaseUrl, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const handshakeResp = await handleLinkHandshakeAction(action, body, deviceSerial, admin);
  if (handshakeResp) return handshakeResp;

  const serverNow = new Date();
  const serverNowIso = serverNow.toISOString();

  if (action === "exchange_linked") {
    return handleExchangeLinked({
      admin,
      supabaseUrl,
      jwtSecret,
      body,
      deviceSerial,
      serverNow,
      serverNowIso,
    });
  }

  if (action !== "exchange_master") {
    return jsonResponse({ error: "Unsupported action." }, 400);
  }

  const licenseKey = String(body.license_key ?? "").trim();
  const devicePubKey = String(body.device_public_key ?? "").trim().toLowerCase();
  if (!/^[0-9a-f]{64}$/.test(devicePubKey)) {
    return jsonResponse({ error: "Valid device_public_key (64 hex chars) is required." }, 400);
  }
  const ts = body.timestamp;
  if (!isTimestampFresh(ts)) {
    return jsonResponse({ error: "Stale timestamp.", server_now_utc: serverNowIso }, 401);
  }
  const masterProofOk = await verifyDeviceProof(
    `exchange_master|${deviceSerial}|${ts}`,
    body.signature,
    devicePubKey,
  );
  if (!masterProofOk) return jsonResponse({ error: "Invalid Master device proof signature." }, 401);

  const parts = licenseKey.split(".");
  if (parts.length !== 3 || parts[0] !== "CP1") {
    return jsonResponse({ error: "Invalid CP1 license key format." }, 401);
  }
  let payloadBytes: Uint8Array;
  let sigBytes: Uint8Array;
  let payload: LicensePayload;
  try {
    payloadBytes = base64UrlDecode(parts[1]);
    sigBytes = base64UrlDecode(parts[2]);
    if (!(await verifyEd25519Raw(payloadBytes, sigBytes, ed25519PubHex))) {
      return jsonResponse({ error: "License signature verification failed." }, 401);
    }
    payload = JSON.parse(new TextDecoder().decode(payloadBytes)) as LicensePayload;
  } catch {
    return jsonResponse({ error: "Malformed license encoding or payload." }, 401);
  }
  if (normalizeSerial(payload.hw) !== deviceSerial) {
    return jsonResponse({ error: "License hardware serial mismatch." }, 403);
  }
  const keyExpDate = parseStrictExpiryUtc(payload.exp ?? null);
  if (!keyExpDate) return jsonResponse({ error: "Invalid license expiry date." }, 400);
  const keyExpIso = keyExpDate.toISOString();

  const { data: ctrlRow } = await admin
    .from("license_controls")
    .select("status, base_expires_at, override_expires_at, adjust_days, max_devices, reason, business_name")
    .eq("device_serial", deviceSerial)
    .maybeSingle();

  const ctrl = ctrlRow as ControlRow | null;
  if (ctrl && (ctrl.status === "suspended" || ctrl.status === "revoked")) {
    return jsonResponse({
      error: "License disabled by owner.",
      status: ctrl.status,
      reason: ctrl.reason,
      server_now_utc: serverNowIso,
    }, 403);
  }

  const { effectiveExp, baseResolvedIso } = computeEffectiveExpiry(keyExpIso, ctrl);
  if (!effectiveExp || effectiveExp.getTime() < serverNow.getTime()) {
    return jsonResponse({
      error: "License expired.",
      effective_expires_at: effectiveExp?.toISOString() ?? null,
      remaining_days: 0,
      server_now_utc: serverNowIso,
    }, 403);
  }

  const { data: tenantId, error: tenErr } = await admin.rpc("rpc_ensure_tenant", {
    p_master_serial: deviceSerial,
    p_device_serial: deviceSerial,
    p_business_name: payload.co ?? "Classico Pro",
  });
  if (tenErr || !tenantId) {
    return jsonResponse({ error: safeErrorMessage(tenErr?.message, "Failed to resolve tenant.") }, 403);
  }

  const resolvedMaxDevices = Math.min(50, Math.max(1, ctrl?.max_devices ?? payload.max_dev ?? 10));
  const resolvedBusiness = ctrl?.business_name || payload.co || "Classico Pro";

  // Race-safe control row creation/advance (never overwrites `status` if suspended!)
  if (!ctrl) {
    const { error: insCtrlErr } = await admin.from("license_controls").insert({
      device_serial: deviceSerial,
      tenant_id: tenantId,
      business_name: resolvedBusiness,
      status: "active",
      base_expires_at: baseResolvedIso,
      max_devices: resolvedMaxDevices,
      updated_at: serverNowIso,
    });
    if (insCtrlErr && !insCtrlErr.message.includes("duplicate")) {
      return jsonResponse({ error: "Failed to persist license metadata." }, 500);
    }
  } else if (baseResolvedIso && baseResolvedIso !== ctrl.base_expires_at) {
    await admin
      .from("license_controls")
      .update({
        tenant_id: tenantId,
        base_expires_at: baseResolvedIso,
        updated_at: serverNowIso,
      })
      .eq("device_serial", deviceSerial)
      .eq("status", "active");
  }

  // Sync tenants.max_devices from authoritative license_controls / CP1 key (fixes S2-H2).
  await admin
    .from("tenants")
    .update({ max_devices: resolvedMaxDevices, updated_at: serverNowIso })
    .eq("id", tenantId);

  const platform = String(body.platform ?? "windows");
  const { data: existingDevice } = await admin
    .from("tenant_devices")
    .select("id, bound_public_key, is_master, is_active, deleted_at")
    .eq("tenant_id", tenantId)
    .eq("device_serial", deviceSerial)
    .maybeSingle();

  let deviceId: string;
  if (existingDevice) {
    if (!existingDevice.is_master || !existingDevice.is_active || existingDevice.deleted_at) {
      return jsonResponse({ error: "Device is not an active Master." }, 403);
    }
    if (existingDevice.bound_public_key && existingDevice.bound_public_key.toLowerCase() !== devicePubKey) {
      return jsonResponse({ error: "Master device key mismatch." }, 403);
    }
    deviceId = existingDevice.id;
    const { error: updErr } = await admin
      .from("tenant_devices")
      .update({
        last_seen_at: serverNowIso,
        bound_public_key: existingDevice.bound_public_key ?? devicePubKey,
      })
      .eq("id", deviceId)
      .or(`bound_public_key.is.null,bound_public_key.eq.${devicePubKey}`);
    if (updErr) return jsonResponse({ error: "Failed to update device session." }, 409);
  } else {
    const { data: created, error: devErr } = await admin
      .from("tenant_devices")
      .insert({
        tenant_id: tenantId,
        device_serial: deviceSerial,
        bound_public_key: devicePubKey,
        device_label: "الجهاز الرئيسي",
        platform: ["windows", "android", "macos", "linux"].includes(platform) ? platform : "windows",
        role: "owner",
        is_master: true,
        is_active: true,
        last_seen_at: serverNowIso,
      })
      .select("id")
      .single();
    if (devErr || !created) {
      return jsonResponse({ error: safeErrorMessage(devErr?.message, "Device registration failed.") }, 400);
    }
    deviceId = created.id;
  }

  const token = await mintToken({
    supabaseUrl,
    jwtSecret,
    tenantId: String(tenantId),
    deviceId,
    deviceSerial,
    role: "owner",
    isMaster: true,
    branchId: null,
  });

  return jsonResponse({
    ...token,
    server_now_utc: serverNowIso,
    tenant_id: tenantId,
    device_id: deviceId,
    is_master: true,
    role: "owner",
    business_name: resolvedBusiness,
    base_expires_at: baseResolvedIso,
    effective_expires_at: effectiveExp.toISOString(),
    remaining_days: computeRemainingDays(effectiveExp, serverNow),
    max_devices: resolvedMaxDevices,
    license_status: ctrl?.status ?? "active",
  });
});
