// Shared deterministic utilities for Classico Pro v4 Sprint 9 migration.
// - Exact decimal -> integer piasters (BigInt, x100, half-up rounding, zero float drift)
// - Deterministic RFC-4122-shaped UUIDs for idempotent re-runs
// - PBKDF2-HMAC-SHA256 matching Dart `SecretHasher` format 1:1
// - Magic-byte image extraction (zero Base64 in Postgres)
// - Hardcoded isolation guards blocking CountMarble & Legacy target refs

import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';

export const FORBIDDEN_TARGET_REFS = new Set([
  'tzhxoutkaaeluewrazri', // CountMarble production project (DO NOT TOUCH!)
  'qhlxmdbvvqelgbyzpugt', // Legacy Classico v3 project (read-only export only!)
]);

export const DEFAULT_PBKDF2_ITERATIONS = 120000;

export function assertSafeTargetRef(urlOrRef) {
  const hay = String(urlOrRef || '').toLowerCase();
  for (const forbidden of FORBIDDEN_TARGET_REFS) {
    if (hay.includes(forbidden)) {
      throw new Error(
        `ISOLATION_GUARD_BLOCKED: Refusing to write to forbidden project ref "${forbidden}".`,
      );
    }
  }
}

export function buildSupabaseHeaders(serviceKey, extra = {}) {
  const key = String(serviceKey || '');
  const headers = { apikey: key, ...extra };
  if (!key.startsWith('sb_')) {
    headers.Authorization = `Bearer ${key}`;
  }
  return headers;
}

export function extractProjectRef(url) {
  const m = String(url || '').match(/^https:\/\/([a-z0-9-]+)\.supabase\.co/i);
  return m ? m[1].toLowerCase() : '';
}

/**
 * Parses a decimal EGP value (number or string, supports Arabic-Indic digits)
 * into exact integer piasters (BigInt, x100) using half-up rounding.
 * Never uses binary float multiplication `x * 100`.
 */
export function egpToPiasters(value) {
  if (value === null || value === undefined || value === '' || typeof value === 'boolean') return 0n;
  let str;
  if (typeof value === 'bigint') return value * 100n;
  if (typeof value === 'number') {
    if (!Number.isFinite(value)) return 0n;
    // Normalize scientific notation & JS IEEE noise beyond 8 decimals
    str = value.toFixed(8).replace(/\.?0+$/, '');
  } else {
    str = String(value)
      .trim()
      .replace(/[٠-٩]/g, (d) => String('٠١٢٣٤٥٦٧٨٩'.indexOf(d)))
      .replace(/٫/g, '.')
      .replace(/,/g, '');
  }
  if (!str || str === '-' || str === '+') return 0n;
  const neg = str.startsWith('-');
  const unsigned = neg || str.startsWith('+') ? str.slice(1) : str;
  const parts = unsigned.split('.');
  if (parts.length > 2 || !/^\d*$/.test(parts[0]) || !/^\d*$/.test(parts[1] || '')) {
    throw new Error(`INVALID_MONEY_VALUE: "${value}"`);
  }
  const whole = BigInt(parts[0] || '0');
  const fracRaw = parts[1] || '';
  const fracPadded = (fracRaw + '000').slice(0, 3);
  let piasters = whole * 100n + BigInt(fracPadded.slice(0, 2));
  const thirdDigit = Number(fracPadded[2]);
  if (thirdDigit >= 5) {
    piasters += 1n;
  }
  return neg ? -piasters : piasters;
}

export function formatPiastersEgp(p) {
  const val = typeof p === 'bigint' ? p : BigInt(p || 0);
  const neg = val < 0n;
  const abs = neg ? -val : val;
  const whole = abs / 100n;
  const frac = String(abs % 100n).padStart(2, '0');
  return `${neg ? '-' : ''}${whole.toString()}.${frac}`;
}

export function piastersToJsonInt(p) {
  const val = typeof p === 'bigint' ? p : BigInt(p || 0);
  const asNum = Number(val);
  if (!Number.isSafeInteger(asNum)) {
    throw new Error(`PIASTERS_SAFE_INT_OVERFLOW: ${val.toString()}`);
  }
  return asNum;
}

/**
 * Deterministic UUID derived from SHA-256(namespace | key).
 * Guarantees idempotent re-imports without duplicate rows.
 */
export function detUuid(namespace, key) {
  const hash = crypto
    .createHash('sha256')
    .update(`classico-pro-v4-mig|${namespace}|${key}`)
    .digest();
  const bytes = Buffer.from(hash.subarray(0, 16));
  bytes[6] = (bytes[6] & 0x0f) | 0x40; // version nibble
  bytes[8] = (bytes[8] & 0x3f) | 0x80; // RFC 4122 variant
  const hex = bytes.toString('hex');
  return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20, 32)}`;
}

/**
 * Encodes Buffer to base64url WITH `=` padding (matches Dart `base64Url.encode`).
 */
export function toBase64UrlPadded(buf) {
  return buf.toString('base64').replace(/\+/g, '-').replace(/\//g, '_');
}

/**
 * Formats password hash identically to Dart `SecretHasher.hashSecret`:
 * `pbkdf2_sha256$<iterations>$<salt_b64url>$<hash_b64url>`
 * Uses deterministic salt option ONLY when explicitly passed in tests;
 * production migrations ALWAYS generate random 16-byte salts.
 */
export function hashPasswordPbkdf2(
  plaintext,
  { iterations = DEFAULT_PBKDF2_ITERATIONS, saltOverride = null } = {},
) {
  const safePlain = String(plaintext || '');
  const salt = saltOverride ? Buffer.from(saltOverride) : crypto.randomBytes(16);
  const derived = crypto.pbkdf2Sync(safePlain, salt, iterations, 32, 'sha256');
  return `pbkdf2_sha256$${iterations}$${toBase64UrlPadded(salt)}$${toBase64UrlPadded(derived)}`;
}

export function normalizeIsoUtc(raw, fallbackIso = '2026-01-01T00:00:00.000Z') {
  if (!raw) return fallbackIso;
  if (typeof raw === 'number' && Number.isFinite(raw)) {
    const d = new Date(raw);
    return Number.isNaN(d.getTime()) ? fallbackIso : d.toISOString();
  }
  const s = String(raw).trim();
  if (!s) return fallbackIso;
  const d = new Date(s);
  return Number.isNaN(d.getTime()) ? fallbackIso : d.toISOString();
}

/** Cairo business date `YYYY-MM-DD` (DST-aware via Intl). */
export function toCairoDate(isoUtc) {
  const d = new Date(isoUtc);
  if (Number.isNaN(d.getTime())) return '2026-01-01';
  const fmt = new Intl.DateTimeFormat('en-CA', {
    timeZone: 'Africa/Cairo',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  });
  return fmt.format(d);
}

/** Extracts real image bytes from a Base64 data URL (detects true MIME via magic bytes). */
export function extractLogoAsset(dataUrl, tenantId, outDir) {
  if (!dataUrl || typeof dataUrl !== 'string' || !dataUrl.startsWith('data:')) {
    return null;
  }
  const commaIdx = dataUrl.indexOf(',');
  if (commaIdx < 0) return null;
  const b64 = dataUrl.slice(commaIdx + 1).trim();
  if (!b64) return null;
  const bytes = Buffer.from(b64, 'base64');
  if (bytes.length === 0) return null;

  let ext = 'png';
  let mime = 'image/png';
  if (bytes.length >= 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) {
    ext = 'jpg';
    mime = 'image/jpeg';
  } else if (
    bytes.length >= 8 &&
    bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e && bytes[3] === 0x47
  ) {
    ext = 'png';
    mime = 'image/png';
  } else if (
    bytes.length >= 12 &&
    bytes.subarray(0, 4).toString('ascii') === 'RIFF' &&
    bytes.subarray(8, 12).toString('ascii') === 'WEBP'
  ) {
    ext = 'webp';
    mime = 'image/webp';
  }

  const contentHash = crypto.createHash('sha256').update(bytes).digest('hex');
  const fileName = `brand_logo.${ext}`;
  const objectKey = `tenants/${tenantId}/${fileName}`;
  let localPath = null;
  if (outDir) {
    fs.mkdirSync(outDir, { recursive: true });
    localPath = path.join(outDir, fileName);
    fs.writeFileSync(localPath, bytes);
  }
  return { fileName, objectKey, mime, contentHash, byteLength: bytes.length, localPath };
}

export function normalizeLegacyCategory(rawCategory) {
  const s = String(rawCategory || '').trim().toLowerCase();
  const map = {
    'بضاعة': 'goods',
    goods: 'goods',
    'كهرباء': 'electricity',
    electricity: 'electricity',
    'غاز': 'gas',
    gas: 'gas',
    'مياه': 'water',
    water: 'water',
    'إيجار': 'rent',
    'ايجار': 'rent',
    rent: 'rent',
    'قطع غيار': 'spare_parts',
    spare_parts: 'spare_parts',
    'صيانة': 'maintenance',
    maintenance: 'maintenance',
    'نثرية': 'petty',
    petty: 'petty',
    'أخرى': 'other',
    'اخرى': 'other',
    other: 'other',
  };
  return map[s] || 'other';
}

export function normalizeDeviceCategory(rawName) {
  const s = String(rawName || '').toLowerCase();
  if (s.includes('بلياردو') || s.includes('billiard') || s.includes('pool')) return 'billiard';
  if (s.includes('تنس') || s.includes('بينج') || s.includes('ping') || s.includes('pong')) {
    return 'ping_pong';
  }
  if (s.includes('ps') || s.includes('بلاي') || s.includes('play') || s.includes('جهاز')) {
    return 'playstation';
  }
  return 'other';
}

export function normalizeMenuCategoryKey(rawName) {
  const s = String(rawName || '').toLowerCase();
  if (s.includes('وافل') || s.includes('waffle')) return 'waffle';
  if (s.includes('بان كيك') || s.includes('pancake')) return 'pancake';
  if (s.includes('ساندوتش') || s.includes('كريب') || s.includes('برجر') || s.includes('sandwich')) {
    return 'sandwich';
  }
  if (s.includes('موهيتو') || s.includes('mojito')) return 'mojito';
  if (s.includes('بيبسي') || s.includes('كانز') || s.includes('كولا') || s.includes('سبرايت') || s.includes('can')) {
    return 'soda';
  }
  if (s.includes('اندومي') || s.includes('نودلز') || s.includes('indomie')) return 'noodles';
  if (s.includes('ميلك') || s.includes('لبن') || s.includes('shake')) return 'milkshake';
  if (s.includes('ايس') || s.includes('آيس') || s.includes('سموذي') || s.includes('smoothie')) {
    return 'smoothie';
  }
  if (s.includes('عصير') || s.includes('juice')) return 'juice';
  if (s.includes('قهوة') || s.includes('نسكافيه') || s.includes('كابتشينو') || s.includes('coffee') || s.includes('لاتيه')) {
    return 'coffee';
  }
  if (s.includes('شاي') || s.includes('ينسون') || s.includes('نعناع') || s.includes('tea')) return 'tea';
  if (s.includes('مياه') || s.includes('ماء') || s.includes('water')) return 'water';
  if (s.includes('شيشة') || s.includes('معسل') || s.includes('فحم') || s.includes('shisha')) return 'shisha';
  return 'other';
}

export function writeJsonNoBom(filePath, obj) {
  fs.mkdirSync(path.dirname(filePath), { recursive: true });
  fs.writeFileSync(filePath, JSON.stringify(obj, null, 2), 'utf8');
}

export function readJsonStripBom(filePath) {
  let raw = fs.readFileSync(filePath, 'utf8');
  if (raw.charCodeAt(0) === 0xfeff) raw = raw.slice(1);
  return JSON.parse(raw);
}
