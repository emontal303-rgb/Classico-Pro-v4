// Shared helpers for `device-exchange-token` (effective expiry parity,
// short-lived HS256 JWT minting, and `exchange_linked` subordinate flow).

import type { SupabaseClient } from "https://esm.sh/@supabase/supabase-js@2";
import {
  computeRemainingDays,
  isTimestampFresh,
  jsonResponse,
  normalizeSerial,
  parseStrictExpiryUtc,
  signDeviceJwtHs256,
} from "./crypto.ts";
import { verifyDeviceProof } from "./link_handshake.ts";

export const JWT_TTL_SECONDS = 900;

export type ControlRow = {
  status: string;
  base_expires_at: string | null;
  override_expires_at: string | null;
  adjust_days: number;
  max_devices: number;
  reason: string | null;
  business_name: string | null;
};

export function computeEffectiveExpiry(
  baseIso: string | null,
  ctrl: ControlRow | null,
): { effectiveExp: Date | null; baseResolvedIso: string | null } {
  const keyBase = parseStrictExpiryUtc(baseIso);
  const ctrlBase = parseStrictExpiryUtc(ctrl?.base_expires_at ?? null);
  // Advance base_expires_at when a NEWER renewed CP1 key is presented (fixes S2-C4).
  let chosenBase: Date | null = ctrlBase ?? keyBase;
  if (keyBase && (!ctrlBase || keyBase.getTime() > ctrlBase.getTime())) {
    chosenBase = keyBase;
  }

  const override = parseStrictExpiryUtc(ctrl?.override_expires_at ?? null);
  const anchor = override ?? chosenBase;
  if (!anchor) {
    return {
      effectiveExp: null,
      baseResolvedIso: chosenBase?.toISOString() ?? null,
    };
  }

  const adjDays = Number.isFinite(ctrl?.adjust_days)
    ? Math.trunc(ctrl!.adjust_days)
    : 0;
  return {
    effectiveExp: new Date(anchor.getTime() + adjDays * 86_400_000),
    baseResolvedIso: chosenBase?.toISOString() ?? null,
  };
}

export async function mintToken(params: {
  supabaseUrl: string;
  jwtSecret: string;
  tenantId: string;
  deviceId: string;
  deviceSerial: string;
  role: string;
  isMaster: boolean;
  branchId: string | null;
}): Promise<{ access_token: string; expires_at: string; expires_in: number }> {
  const nowSec = Math.floor(Date.now() / 1000);
  const expSec = nowSec + JWT_TTL_SECONDS;
  const token = await signDeviceJwtHs256(
    {
      iss: `${params.supabaseUrl}/auth/v1`,
      aud: "authenticated",
      role: "authenticated",
      sub: params.deviceId,
      iat: nowSec,
      exp: expSec,
      app_metadata: {
        tenant_id: params.tenantId,
        device_id: params.deviceId,
        device_serial: params.deviceSerial,
        device_role: params.role,
        is_master: params.isMaster,
        branch_id: params.branchId,
      },
    },
    params.jwtSecret,
  );
  return {
    access_token: token,
    expires_at: new Date(expSec * 1000).toISOString(),
    expires_in: JWT_TTL_SECONDS,
  };
}

export async function handleExchangeLinked(params: {
  admin: SupabaseClient;
  supabaseUrl: string;
  jwtSecret: string;
  body: Record<string, unknown>;
  deviceSerial: string;
  serverNow: Date;
  serverNowIso: string;
}): Promise<Response> {
  const { admin, supabaseUrl, jwtSecret, body, deviceSerial, serverNow, serverNowIso } = params;
  const ts = body.timestamp;
  const pubKey = String(body.device_public_key ?? "").trim().toLowerCase();
  if (!isTimestampFresh(ts)) {
    return jsonResponse({ error: "Stale timestamp.", server_now_utc: serverNowIso }, 401);
  }
  const { data: grant, error: grantErr } = await admin
    .from("linked_device_grants")
    .select("employee_serial, master_serial, tenant_id, branch_id, bound_public_key, employee_name, role, is_active, permissions_json")
    .eq("employee_serial", deviceSerial)
    .maybeSingle();
  if (grantErr || !grant || !grant.is_active) {
    return jsonResponse({ error: "No active link grant for this device.", server_now_utc: serverNowIso }, 403);
  }
  const expectedPub = String(grant.bound_public_key ?? "").trim().toLowerCase();
  if (expectedPub && expectedPub !== pubKey) {
    return jsonResponse({ error: "Device proof key mismatch." }, 403);
  }
  const ok = await verifyDeviceProof(`exchange_linked|${deviceSerial}|${ts}`, body.signature, pubKey);
  if (!ok) return jsonResponse({ error: "Invalid device proof signature." }, 401);

  if (!expectedPub) {
    const { error: bindErr } = await admin
      .from("linked_device_grants")
      .update({ bound_public_key: pubKey })
      .eq("employee_serial", deviceSerial)
      .is("bound_public_key", null);
    if (bindErr) return jsonResponse({ error: "Failed to bind device key." }, 409);
  }

  const { data: masterCtrl } = await admin
    .from("license_controls")
    .select("status, base_expires_at, override_expires_at, adjust_days, max_devices, reason, business_name")
    .eq("device_serial", normalizeSerial(grant.master_serial))
    .maybeSingle();

  const ctrl = masterCtrl as ControlRow | null;
  // Fail closed if master license_controls row is missing (fixes S2-M3).
  if (!ctrl || ctrl.status === "suspended" || ctrl.status === "revoked") {
    return jsonResponse({
      error: "Master subscription is unavailable, suspended, or revoked.",
      status: ctrl?.status ?? "revoked",
      reason: ctrl?.reason ?? null,
      server_now_utc: serverNowIso,
    }, 403);
  }
  const { effectiveExp } = computeEffectiveExpiry(null, ctrl);
  if (!effectiveExp || effectiveExp.getTime() < serverNow.getTime()) {
    return jsonResponse({
      error: "Master subscription expired.",
      effective_expires_at: effectiveExp?.toISOString() ?? null,
      remaining_days: 0,
      server_now_utc: serverNowIso,
    }, 403);
  }

  const { data: deviceRow } = await admin
    .from("tenant_devices")
    .select("id, is_active, deleted_at, role, branch_id, permissions_json, device_label")
    .eq("tenant_id", grant.tenant_id)
    .eq("device_serial", deviceSerial)
    .maybeSingle();
  if (!deviceRow || !deviceRow.is_active || deviceRow.deleted_at) {
    return jsonResponse({ error: "Linked device record is inactive.", server_now_utc: serverNowIso }, 403);
  }

  const liveRole = String(deviceRow.role ?? grant.role);
  const liveBranchId = deviceRow.branch_id ?? grant.branch_id ?? null;
  const livePerms = deviceRow.permissions_json ?? grant.permissions_json ?? {};
  const token = await mintToken({
    supabaseUrl,
    jwtSecret,
    tenantId: grant.tenant_id,
    deviceId: deviceRow.id,
    deviceSerial,
    role: liveRole,
    isMaster: false,
    branchId: liveBranchId,
  });

  return jsonResponse({
    ...token,
    server_now_utc: serverNowIso,
    tenant_id: grant.tenant_id,
    device_id: deviceRow.id,
    master_serial: grant.master_serial,
    business_name: ctrl.business_name ?? "Classico Pro",
    employee_name: deviceRow.device_label || grant.employee_name,
    role: liveRole,
    is_master: false,
    branch_id: liveBranchId,
    permissions_json: livePerms,
    effective_expires_at: effectiveExp.toISOString(),
    remaining_days: computeRemainingDays(effectiveExp, serverNow),
    max_devices: ctrl.max_devices ?? 10,
    license_status: ctrl.status,
  });
}
