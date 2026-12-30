// Shared crypto, canonical UTC expiry & HTTP helpers for Classico Pro v4
// Supabase Edge Functions (pure Web Crypto API, zero external crypto deps).

const MS_PER_DAY = 86_400_000;
const UUID_RE =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function corsHeaders(isAdminEndpoint = false): Record<string, string> {
  const configured = isAdminEndpoint
    ? (Deno.env.get("PORTAL_ALLOWED_ORIGIN") ?? "").trim()
    : "";
  return {
    "Access-Control-Allow-Origin": configured || "*",
    "Access-Control-Allow-Headers":
      "authorization, x-client-info, apikey, content-type, x-admin-secret",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
  };
}

export function jsonResponse(
  payload: unknown,
  status = 200,
  isAdminEndpoint = false,
): Response {
  return new Response(JSON.stringify(payload), {
    status,
    headers: {
      ...corsHeaders(isAdminEndpoint),
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": "no-store",
    },
  });
}

export function normalizeSerial(raw: unknown): string {
  return String(raw ?? "").replace(/\s+/g, "").toUpperCase();
}

export function isValidUuid(raw: string): boolean {
  return UUID_RE.test(raw.trim());
}

/**
 * Constant-time string equality that does NOT leak secret length by hashing
 * both inputs with SHA-256 first.
 */
export async function timingSafeEqual(a: string, b: string): Promise<boolean> {
  const enc = new TextEncoder();
  const [ha, hb] = await Promise.all([
    crypto.subtle.digest("SHA-256", enc.encode(a)),
    crypto.subtle.digest("SHA-256", enc.encode(b)),
  ]);
  const ab = new Uint8Array(ha);
  const bb = new Uint8Array(hb);
  let diff = 0;
  for (let i = 0; i < ab.length; i++) {
    diff |= ab[i] ^ bb[i];
  }
  return diff === 0;
}

export function hexToBytes(hex: string): Uint8Array {
  const clean = hex.trim().toLowerCase();
  if (!/^[0-9a-f]+$/.test(clean) || clean.length % 2 !== 0) {
    throw new Error("INVALID_HEX");
  }
  const out = new Uint8Array(clean.length / 2);
  for (let i = 0; i < out.length; i++) {
    out[i] = parseInt(clean.slice(i * 2, i * 2 + 2), 16);
  }
  return out;
}

export function base64UrlDecode(input: string): Uint8Array {
  const normalized = input.replace(/-/g, "+").replace(/_/g, "/");
  const pad =
    normalized.length % 4 === 0 ? "" : "=".repeat(4 - (normalized.length % 4));
  const binary = atob(normalized + pad);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes;
}

export function base64UrlEncode(bytes: Uint8Array): string {
  let binary = "";
  for (let i = 0; i < bytes.length; i++) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary)
    .replace(/\+/g, "-")
    .replace(/\//g, "_")
    .replace(/=+$/g, "");
}

export async function verifyEd25519Raw(
  message: Uint8Array,
  signature: Uint8Array,
  publicKeyHex: string,
): Promise<boolean> {
  if (signature.length !== 64 || !/^[0-9a-f]{64}$/i.test(publicKeyHex.trim())) {
    return false;
  }
  try {
    const pubBytes = hexToBytes(publicKeyHex);
    const key = await crypto.subtle.importKey(
      "raw",
      pubBytes as BufferSource,
      { name: "Ed25519" },
      false,
      ["verify"],
    );
    return await crypto.subtle.verify(
      "Ed25519",
      key,
      signature as BufferSource,
      message as BufferSource,
    );
  } catch {
    return false;
  }
}

export async function signDeviceJwtHs256(
  claims: Record<string, unknown>,
  secret: string,
): Promise<string> {
  const enc = new TextEncoder();
  const headerB64 = base64UrlEncode(
    enc.encode(JSON.stringify({ alg: "HS256", typ: "JWT" })),
  );
  const payloadB64 = base64UrlEncode(enc.encode(JSON.stringify(claims)));
  const signingInput = `${headerB64}.${payloadB64}`;
  const key = await crypto.subtle.importKey(
    "raw",
    enc.encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sig = await crypto.subtle.sign("HMAC", key, enc.encode(signingInput));
  return `${signingInput}.${base64UrlEncode(new Uint8Array(sig))}`;
}

/**
 * Canonical strict expiry parser matching Portal JS and Dart `LicenseModels`:
 * - Date-only `YYYY-MM-DD`: validates real Gregorian calendar date (rejects
 *   `2027-02-31`!) and returns `YYYY-MM-DDT23:59:59.000Z`.
 * - Full ISO-8601 timestamp with `Z` or `±HH:MM`: preserves exact UTC instant.
 */
export function parseStrictExpiryUtc(raw: string | null | undefined): Date | null {
  if (!raw) return null;
  const trimmed = raw.trim();
  const dateOnly = /^(\d{4})-(\d{2})-(\d{2})$/.exec(trimmed);
  if (dateOnly) {
    const year = Number(dateOnly[1]);
    const month = Number(dateOnly[2]);
    const day = Number(dateOnly[3]);
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    const dt = new Date(Date.UTC(year, month - 1, day, 23, 59, 59, 0));
    if (
      dt.getUTCFullYear() !== year ||
      dt.getUTCMonth() !== month - 1 ||
      dt.getUTCDate() !== day
    ) {
      return null;
    }
    return dt;
  }
  if (!/(Z|[+-]\d{2}:\d{2})$/i.test(trimmed)) return null;
  const parsed = new Date(trimmed);
  return Number.isNaN(parsed.getTime()) ? null : parsed;
}

/** Exact remaining days formula shared by Portal, Edge Functions, and Dart App. */
export function computeRemainingDays(
  expiresAtUtc: Date | null,
  serverNowUtc: Date = new Date(),
): number {
  if (!expiresAtUtc) return 0;
  const diffMs = expiresAtUtc.getTime() - serverNowUtc.getTime();
  if (diffMs <= 0) return 0;
  return Math.ceil(diffMs / MS_PER_DAY);
}

export function isTimestampFresh(
  rawTs: unknown,
  maxSkewSeconds = 300,
): boolean {
  const ts = Number(rawTs);
  if (!Number.isFinite(ts) || ts <= 0) return false;
  const nowSec = Math.floor(Date.now() / 1000);
  return Math.abs(nowSec - ts) <= maxSkewSeconds;
}

export function safeErrorMessage(codeOrMsg: string | undefined, fallback: string): string {
  if (!codeOrMsg) return fallback;
  const known = codeOrMsg.match(/^[A-Z0-9_]+/);
  return known ? known[0] : fallback;
}
