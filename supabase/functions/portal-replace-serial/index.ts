// Supabase Edge Function: portal-replace-serial (Hardened)
// Executes `public.rpc_replace_master_serial` server-side using `service_role`.

import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import {
  corsHeaders,
  jsonResponse,
  normalizeSerial,
  safeErrorMessage,
  timingSafeEqual,
} from "../_shared/crypto.ts";

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders(true) });
  if (req.method !== "POST") return jsonResponse({ error: "Method not allowed" }, 405, true);

  const expectedSecret = (Deno.env.get("PORTAL_ADMIN_SECRET") ?? "").trim();
  if (!expectedSecret) {
    return jsonResponse({ error: "PORTAL_ADMIN_SECRET is not configured." }, 500, true);
  }
  const providedSecret = (req.headers.get("x-admin-secret") ?? "").trim();
  if (!providedSecret || !(await timingSafeEqual(providedSecret, expectedSecret))) {
    return jsonResponse({ error: "Unauthorized." }, 401, true);
  }

  let body: { old_serial?: string; new_serial?: string; reason?: string };
  try {
    body = await req.json();
  } catch {
    return jsonResponse({ error: "Invalid JSON payload." }, 400, true);
  }

  const oldSerial = normalizeSerial(body.old_serial);
  const newSerial = normalizeSerial(body.new_serial);
  const reason = String(body.reason ?? "").trim() || "Replaced via Classico Pro Owner Portal";

  if (oldSerial.length < 8 || newSerial.length < 8) {
    return jsonResponse({ error: "Both serials must be at least 8 characters." }, 400, true);
  }
  if (oldSerial === newSerial) {
    return jsonResponse({ error: "New serial matches old serial." }, 400, true);
  }

  const supabaseUrl = (Deno.env.get("SUPABASE_URL") ?? "").trim();
  const serviceKey = (Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "").trim();
  if (!supabaseUrl || !serviceKey) {
    return jsonResponse({ error: "Supabase service credentials unavailable." }, 500, true);
  }

  const admin = createClient(supabaseUrl, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { data, error } = await admin.rpc("rpc_replace_master_serial", {
    p_old_serial: oldSerial,
    p_new_serial: newSerial,
    p_reason: reason,
  });
  if (error) {
    return jsonResponse({ error: safeErrorMessage(error.message, "Replacement failed.") }, 400, true);
  }
  return jsonResponse({ ok: true, ...(data ?? {}) }, 200, true);
});
