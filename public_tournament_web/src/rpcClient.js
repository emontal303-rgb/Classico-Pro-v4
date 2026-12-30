/**
 * Hardened Supabase RPC client using `public_slug` EXCLUSIVELY.
 * ZERO `machine_id`, ZERO `tenant_id`, ZERO hardcoded credentials.
 */

const _env = (typeof import.meta !== 'undefined' && import.meta.env) ? import.meta.env : {};
const SUPABASE_URL = (_env.VITE_SUPABASE_URL || '').replace(/\/+$/, '');
const SUPABASE_ANON_KEY = _env.VITE_SUPABASE_ANON_KEY || '';

export async function sha256Hex(raw) {
  const bytes = new TextEncoder().encode(String(raw || '').trim());
  const digest = await crypto.subtle.digest('SHA-256', bytes);
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}

async function callRpc(fnName, body) {
  if (!SUPABASE_URL || !SUPABASE_ANON_KEY) {
    throw new Error('إعدادات الخادم السحابي غير مفعّلة بعد (VITE_SUPABASE_URL / VITE_SUPABASE_ANON_KEY).');
  }
  const res = await fetch(`${SUPABASE_URL}/rest/v1/rpc/${fnName}`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      apikey: SUPABASE_ANON_KEY,
      Authorization: `Bearer ${SUPABASE_ANON_KEY}`,
    },
    body: JSON.stringify(body),
  });
  if (!res.ok) {
    const text = await res.text();
    throw new Error(`HTTP ${res.status}: ${text || 'RPC failed'}`);
  }
  return res.json();
}

export function getPublicTournament(publicSlug) {
  return callRpc('get_public_tournament', { p_public_slug: publicSlug });
}

export function isPublicNicknameTaken(publicSlug, nickname) {
  return callRpc('is_public_nickname_taken', {
    p_public_slug: publicSlug,
    p_nickname: nickname,
  });
}

export async function registerPublicPlayer({
  publicSlug,
  fullName,
  nickname,
  phone,
  logoId,
  senderNumber,
  transactionRef,
  playerPin,
}) {
  const pinHash = playerPin ? await sha256Hex(playerPin) : null;
  return callRpc('register_public_player', {
    p_public_slug: publicSlug,
    p_full_name: fullName,
    p_nickname: nickname,
    p_phone: phone,
    p_logo_id: Number(logoId) || 0,
    p_sender_number: senderNumber || null,
    p_transaction_ref: transactionRef || null,
    p_player_pin_hash: pinHash,
  });
}

export async function verifyPlayerLogin({ publicSlug, nickname, playerPin }) {
  const pinHash = await sha256Hex(playerPin);
  return callRpc('verify_player_login', {
    p_public_slug: publicSlug,
    p_nickname: nickname,
    p_player_pin_hash: pinHash,
  });
}

/** Computes sorted standings (`Points -> GD -> GF -> H2H`) directly from public payload. */
export function computeStandings(players, matches, groupFilter = 'all') {
  const approved = (players || []).filter(
    (p) =>
      p.approval_status === 'approved' &&
      (groupFilter === 'all' || String(p.group_index) === String(groupFilter)),
  );
  const byId = new Map();
  const h2hPoints = new Map();
  for (const p of approved) {
    byId.set(p.id, { ...p, played: 0, wins: 0, draws: 0, losses: 0, gf: 0, ga: 0, points: 0 });
  }
  for (const m of matches || []) {
    if (!m.is_completed || m.is_bye) continue;
    if (m.stage && m.stage !== 'group' && m.stage !== 'league') continue;
    const a = byId.get(m.player_a_id);
    const b = byId.get(m.player_b_id);
    if (!a || !b) continue;
    const sa = Number(m.score_a ?? 0);
    const sb = Number(m.score_b ?? 0);
    a.played++; b.played++;
    a.gf += sa; a.ga += sb;
    b.gf += sb; b.ga += sa;
    const keyAB = `${a.id}|${b.id}`;
    const keyBA = `${b.id}|${a.id}`;
    if (sa > sb) {
      a.wins++; a.points += 3; b.losses++;
      h2hPoints.set(keyAB, (h2hPoints.get(keyAB) || 0) + 3);
    } else if (sb > sa) {
      b.wins++; b.points += 3; a.losses++;
      h2hPoints.set(keyBA, (h2hPoints.get(keyBA) || 0) + 3);
    } else {
      a.draws++; b.draws++; a.points += 1; b.points += 1;
      h2hPoints.set(keyAB, (h2hPoints.get(keyAB) || 0) + 1);
      h2hPoints.set(keyBA, (h2hPoints.get(keyBA) || 0) + 1);
    }
  }
  return Array.from(byId.values()).sort((x, y) => {
    if (y.points !== x.points) return y.points - x.points;
    const gdX = x.gf - x.ga;
    const gdY = y.gf - y.ga;
    if (gdY !== gdX) return gdY - gdX;
    if (y.gf !== x.gf) return y.gf - x.gf;
    const h2hX = h2hPoints.get(`${x.id}|${y.id}`) || 0;
    const h2hY = h2hPoints.get(`${y.id}|${x.id}`) || 0;
    if (h2hY !== h2hX) return h2hY - h2hX;
    return String(x.nickname).localeCompare(String(y.nickname), 'ar');
  });
}
