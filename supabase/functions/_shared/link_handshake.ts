// Consent-based link handshake handlers extracted from `device-exchange-token`.
// Verifies Ed25519 possession proofs AND checks any pre-bound device key to
// block unauthorized pending-link claiming (fixes S2-H4).

import type { SupabaseClient } from "https://esm.sh/@supabase/supabase-js@2";
import {
  base64UrlDecode,
  isTimestampFresh,
  isValidUuid,
  jsonResponse,
  safeErrorMessage,
  verifyEd25519Raw,
} from "./crypto.ts";

export async function verifyDeviceProof(
  message: string,
  sigB64Url: unknown,
  pubKeyHex: unknown,
): Promise<boolean> {
  if (typeof sigB64Url !== "string" || typeof pubKeyHex !== "string") return false;
  const pub = pubKeyHex.trim().toLowerCase();
  if (!/^[0-9a-f]{64}$/.test(pub)) return false;
  try {
    const sig = base64UrlDecode(sigB64Url);
    return await verifyEd25519Raw(new TextEncoder().encode(message), sig, pub);
  } catch {
    return false;
  }
}

async function assertBoundKeyMatchesOrUnbound(
  admin: SupabaseClient,
  deviceSerial: string,
  pubKey: string,
): Promise<string | null> {
  const { data: grant } = await admin
    .from("linked_device_grants")
    .select("bound_public_key, is_active")
    .eq("employee_serial", deviceSerial)
    .maybeSingle();
  if (grant?.is_active && grant.bound_public_key) {
    if (String(grant.bound_public_key).toLowerCase() !== pubKey) {
      return "Device proof key does not match bound key.";
    }
  }
  const { data: existingDev } = await admin
    .from("tenant_devices")
    .select("bound_public_key, is_active, deleted_at")
    .eq("device_serial", deviceSerial)
    .eq("is_active", true)
    .is("deleted_at", null)
    .limit(1)
    .maybeSingle();
  if (existingDev?.bound_public_key) {
    if (String(existingDev.bound_public_key).toLowerCase() !== pubKey) {
      return "Device proof key does not match registered device key.";
    }
  }
  return null;
}

export async function handleLinkHandshakeAction(
  action: string,
  body: Record<string, unknown>,
  deviceSerial: string,
  admin: SupabaseClient,
): Promise<Response | null> {
  if (action === "fetch_pending_links") {
    const ts = body.timestamp;
    const pubKey = String(body.device_public_key ?? "").trim().toLowerCase();
    if (!isTimestampFresh(ts)) {
      return jsonResponse({ error: "Stale timestamp.", server_now_utc: new Date().toISOString() }, 401);
    }
    const ok = await verifyDeviceProof(
      `fetch_pending_links|${deviceSerial}|${ts}`,
      body.signature,
      pubKey,
    );
    if (!ok) return jsonResponse({ error: "Invalid device proof signature." }, 401);

    const mismatch = await assertBoundKeyMatchesOrUnbound(admin, deviceSerial, pubKey);
    if (mismatch) return jsonResponse({ error: mismatch }, 403);

    const nowIso = new Date().toISOString();
    const { data, error } = await admin
      .from("device_link_requests")
      .select("id, business_name, employee_name, role, platform, expires_at, created_at")
      .eq("target_serial", deviceSerial)
      .eq("status", "pending")
      .gt("expires_at", nowIso)
      .order("created_at", { ascending: false })
      .limit(10);
    if (error) return jsonResponse({ error: safeErrorMessage(error.message, "Query failed.") }, 400);
    return jsonResponse({ requests: data ?? [], server_now_utc: nowIso });
  }

  if (action === "reject_link") {
    const ts = body.timestamp;
    const reqId = String(body.request_id ?? "").trim();
    const pubKey = String(body.device_public_key ?? "").trim().toLowerCase();
    if (!isValidUuid(reqId) || !isTimestampFresh(ts)) {
      return jsonResponse({ error: "Invalid request." }, 400);
    }
    const ok = await verifyDeviceProof(
      `reject_link|${reqId}|${deviceSerial}|${ts}`,
      body.signature,
      pubKey,
    );
    if (!ok) return jsonResponse({ error: "Invalid device proof signature." }, 401);

    const mismatch = await assertBoundKeyMatchesOrUnbound(admin, deviceSerial, pubKey);
    if (mismatch) return jsonResponse({ error: mismatch }, 403);

    const { error } = await admin
      .from("device_link_requests")
      .update({ status: "rejected", updated_at: new Date().toISOString() })
      .eq("id", reqId)
      .eq("target_serial", deviceSerial)
      .eq("status", "pending");
    if (error) return jsonResponse({ error: safeErrorMessage(error.message, "Update failed.") }, 400);
    return jsonResponse({ ok: true, server_now_utc: new Date().toISOString() });
  }

  if (action === "approve_link") {
    const ts = body.timestamp;
    const reqId = String(body.request_id ?? "").trim();
    const pubKey = String(body.device_public_key ?? "").trim().toLowerCase();
    if (!isValidUuid(reqId) || !isTimestampFresh(ts)) {
      return jsonResponse({ error: "Invalid request." }, 400);
    }
    const ok = await verifyDeviceProof(
      `approve_link|${reqId}|${deviceSerial}|${ts}`,
      body.signature,
      pubKey,
    );
    if (!ok) return jsonResponse({ error: "Invalid device proof signature." }, 401);

    const mismatch = await assertBoundKeyMatchesOrUnbound(admin, deviceSerial, pubKey);
    if (mismatch) return jsonResponse({ error: mismatch }, 403);

    const { data: approval, error: appErr } = await admin.rpc("rpc_approve_device_link_request", {
      p_request_id: reqId,
      p_target_serial: deviceSerial,
      p_target_public_key: pubKey,
    });
    if (appErr) return jsonResponse({ error: safeErrorMessage(appErr.message, "Approval failed.") }, 400);
    return jsonResponse({ ok: true, approval, server_now_utc: new Date().toISOString() });
  }

  return null;
}
