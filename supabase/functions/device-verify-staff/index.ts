// Classico Pro v4 — Edge Function: device-verify-staff
// Securely verifies employee username+password OR quick PIN against PBKDF2
// hashes on the server without EVER returning password_hash/pin_hash to any
// client or linked phone. Scoped strictly to the caller's signed JWT tenant_id.

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

function fromBase64(b64: string): Uint8Array {
  const normalized = b64.replace(/-/g, '+').replace(/_/g, '/');
  const padded = normalized + '='.repeat((4 - (normalized.length % 4)) % 4);
  const binary = atob(padded);
  const out = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    out[i] = binary.charCodeAt(i);
  }
  return out;
}

function constantTimeEqual(a: Uint8Array, b: Uint8Array): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff === 0;
}

const CORS_HEADERS: Record<string, string> = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

function jsonResponse(body: Record<string, unknown>, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS_HEADERS, 'Content-Type': 'application/json; charset=utf-8' },
  });
}

async function verifyPbkdf2Sha256(plain: string, encoded: string): Promise<boolean> {
  const parts = encoded.split('$');
  if (parts.length !== 4 || parts[0] !== 'pbkdf2_sha256') return false;
  const iterations = Number(parts[1]);
  if (!Number.isFinite(iterations) || iterations < 10_000 || iterations > 500_000) {
    return false;
  }
  const salt = fromBase64(parts[2]);
  const expected = fromBase64(parts[3]);
  const keyMaterial = await crypto.subtle.importKey(
    'raw',
    new TextEncoder().encode(plain),
    'PBKDF2',
    false,
    ['deriveBits'],
  );
  const derived = new Uint8Array(
    await crypto.subtle.deriveBits(
      { name: 'PBKDF2', hash: 'SHA-256', salt, iterations },
      keyMaterial,
      expected.length * 8,
    ),
  );
  return constantTimeEqual(derived, expected);
}

async function verifyHs256Jwt(
  authHeader: string | null,
  secret: string,
): Promise<{ tenantId: string; exp?: number } | null> {
  if (!authHeader || !authHeader.startsWith('Bearer ') || !secret) return null;
  const token = authHeader.slice(7).trim();
  const segments = token.split('.');
  if (segments.length !== 3) return null;
  try {
    const key = await crypto.subtle.importKey(
      'raw',
      new TextEncoder().encode(secret),
      { name: 'HMAC', hash: 'SHA-256' },
      false,
      ['verify'],
    );
    const sigBytes = fromBase64(
      segments[2].replace(/-/g, '+').replace(/_/g, '/') +
        '='.repeat((4 - (segments[2].length % 4)) % 4),
    );
    const ok = await crypto.subtle.verify(
      'HMAC',
      key,
      sigBytes,
      new TextEncoder().encode(`${segments[0]}.${segments[1]}`),
    );
    if (!ok) return null;
    const padded = segments[1].replace(/-/g, '+').replace(/_/g, '/');
    const json = JSON.parse(atob(padded + '='.repeat((4 - (padded.length % 4)) % 4)));
    const nowSec = Math.floor(Date.now() / 1000);
    if (typeof json.exp === 'number' && json.exp < nowSec) return null;
    const tid = json?.app_metadata?.tenant_id;
    return typeof tid === 'string' && tid.length > 0
      ? { tenantId: tid, exp: json.exp }
      : null;
  } catch {
    return null;
  }
}

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: CORS_HEADERS });
  }
  if (req.method !== 'POST') {
    return jsonResponse({ ok: false, error: 'METHOD_NOT_ALLOWED' }, 405);
  }

  const supabaseUrl = (Deno.env.get('SUPABASE_URL') ?? '').trim();
  const serviceKey = (Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '').trim();
  const jwtSecret = (
    Deno.env.get('DEVICE_JWT_SECRET') ??
    Deno.env.get('SUPABASE_JWT_SECRET') ??
    ''
  ).trim();
  const authHeader = req.headers.get('Authorization');

  if (!supabaseUrl || !serviceKey || !jwtSecret || !authHeader) {
    return jsonResponse({ ok: false, error: 'UNAUTHORIZED' }, 401);
  }

  // Strictly verify HS256 JWT signature & expiration (fail closed!).
  const claims = await verifyHs256Jwt(authHeader, jwtSecret);
  if (!claims) {
    return jsonResponse({ ok: false, error: 'INVALID_SESSION' }, 401);
  }
  const tenantId = claims.tenantId;

  let body: Record<string, unknown>;
  try {
    body = (await req.json()) as Record<string, unknown>;
  } catch {
    return jsonResponse({ ok: false, error: 'INVALID_JSON' }, 400);
  }

  const mode = String(body.mode ?? '').toLowerCase();
  const admin = createClient(supabaseUrl, serviceKey, {
    auth: { persistSession: false },
  });

  if (mode === 'password') {
    const username = String(body.username ?? '').trim().toLowerCase();
    const password = String(body.password ?? '');
    if (!username || !password) {
      return jsonResponse({ ok: false, error: 'MISSING_CREDENTIALS' }, 400);
    }

    const { data: row } = await admin
      .from('users')
      .select('id, tenant_id, branch_id, username, display_name, role, is_protected_admin, permissions_json, password_hash')
      .eq('tenant_id', tenantId)
      .eq('username', username)
      .eq('is_active', true)
      .is('deleted_at', null)
      .maybeSingle();

    if (!row || !row.password_hash || !(await verifyPbkdf2Sha256(password, row.password_hash))) {
      return jsonResponse({ ok: false, error: 'INVALID_CREDENTIALS' }, 401);
    }

    const { password_hash: _drop, ...safeUser } = row;
    return jsonResponse({ ok: true, user: safeUser });
  }

  if (mode === 'pin') {
    const pin = String(body.pin ?? '').trim();
    if (!/^\d{4,6}$/.test(pin)) {
      return jsonResponse({ ok: false, error: 'INVALID_PIN_FORMAT' }, 400);
    }

    const { data: rows } = await admin
      .from('users')
      .select('id, tenant_id, branch_id, username, display_name, role, is_protected_admin, permissions_json, pin_hash')
      .eq('tenant_id', tenantId)
      .eq('is_active', true)
      .is('deleted_at', null)
      .not('pin_hash', 'is', null);

    for (const row of rows ?? []) {
      if (row.pin_hash && (await verifyPbkdf2Sha256(pin, row.pin_hash))) {
        const { pin_hash: _drop, ...safeUser } = row;
        return jsonResponse({ ok: true, user: safeUser });
      }
    }
    return jsonResponse({ ok: false, error: 'INVALID_PIN' }, 401);
  }

  return jsonResponse({ ok: false, error: 'UNKNOWN_MODE' }, 400);
});
