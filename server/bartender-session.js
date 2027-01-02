// Server-only helper, outside the Pages functions routing directory.
const ORIGIN = 'https://pourstl.com';
const HOSTNAME = 'pourstl.com';
const ISSUER = 'pourstl-bartender-session-v1';
const ACTION = 'bartender_session';
const VERIFY_URL = 'https://challenges.cloudflare.com/turnstile/v0/siteverify';
const COOKIE_NAME = '__Host-pour_bartender';
const CONSENT = 'cloud-bartender-v1';
const SESSION_SECONDS = 300;
const VERIFY_TIMEOUT = 5000;
const encoder = new TextEncoder();
const decoder = new TextDecoder('utf-8', { fatal: true });

function b64url(bytes) {
  return btoa(String.fromCharCode(...bytes)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

async function signingKey(value) {
  if (typeof value !== 'string' || !/^[A-Za-z0-9_-]{43}$/.test(value)) throw new Error('Invalid key');
  const bytes = Uint8Array.from(atob(value.replace(/-/g, '+').replace(/_/g, '/')), ch => ch.charCodeAt(0));
  if (bytes.length !== 32 || b64url(bytes) !== value) throw new Error('Invalid key');
  return crypto.subtle.importKey('raw', bytes, { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
}

function v4(value) {
  if (!/^(?:0|[1-9]\d{0,2})(?:\.(?:0|[1-9]\d{0,2})){3}$/.test(value)) return null;
  const parts = value.split('.').map(Number);
  return parts.every(part => part <= 255) ? parts.join('.') : null;
}

// Normalize visitor addresses server-side. IPv6 clients share a /64 actor bucket.
// Never return or log the address; the actor identifier is an HMAC with a secret.
function networkBucket(value) {
  if (typeof value !== 'string' || value.length > 64 || value.trim() !== value) return null;
  const ipv4 = v4(value);
  if (ipv4) return 'v4:' + ipv4;
  if (!value.includes(':') || !/^[0-9a-f:.]+$/i.test(value)) return null;
  try {
    const canonical = new URL('http://[' + value + ']/').hostname.slice(1, -1);
    const sides = canonical.split('::');
    const left = sides[0] ? sides[0].split(':') : [];
    const right = sides[1] ? sides[1].split(':') : [];
    const parts = sides.length === 1 ? left : [...left, ...Array(8 - left.length - right.length).fill('0'), ...right];
    if (parts.length !== 8) return null;
    const nums = parts.map(part => Number.parseInt(part, 16));
    if (nums.some(part => !Number.isInteger(part) || part < 0 || part > 65535)) return null;
    // IPv4-mapped IPv6 must share the equivalent IPv4 actor bucket.
    if (nums.slice(0, 5).every(part => part === 0) && nums[5] === 65535) {
      return 'v4:' + [nums[6] >> 8, nums[6] & 255, nums[7] >> 8, nums[7] & 255].join('.');
    }
    return 'v6:' + nums.slice(0, 4).map(part => part.toString(16)).join(':');
  } catch {
    return null;
  }
}

export async function issuerConfig(env) {
  if (env.BARTENDER_SESSION_ENABLED !== 'true' ||
      typeof env.BARTENDER_TURNSTILE_SITEKEY !== 'string' ||
      !/^[A-Za-z0-9_-]{10,128}$/.test(env.BARTENDER_TURNSTILE_SITEKEY) ||
      typeof env.BARTENDER_TURNSTILE_SECRET !== 'string' ||
      !/^[!-~]{16,512}$/.test(env.BARTENDER_TURNSTILE_SECRET) ||
      new Set([env.BARTENDER_TURNSTILE_SECRET, env.BAR_ASSISTANT_SESSION_KEY,
        env.BAR_ASSISTANT_ACTOR_KEY, env.BAR_ASSISTANT_GATEWAY_TOKEN]).size !== 4) return null;
  try {
    const [sessionKey, actorKey] = await Promise.all([
      signingKey(env.BAR_ASSISTANT_SESSION_KEY), signingKey(env.BAR_ASSISTANT_ACTOR_KEY),
    ]);
    return { sitekey: env.BARTENDER_TURNSTILE_SITEKEY, secret: env.BARTENDER_TURNSTILE_SECRET, sessionKey, actorKey };
  } catch {
    return null;
  }
}

export function visitorBucket(request) {
  // Trusted only on the confirmed Cloudflare public edge, not arbitrary upstream proxy headers.
  return networkBucket(request.headers.get('CF-Connecting-IP'));
}

function json(data, status, extra = {}) {
  return Response.json(data, { status, headers: {
    'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff', ...extra,
  } });
}

const failed = () => json({ error: 'Verification required' }, 401);
const unavailable = () => json({ error: 'Assistant unavailable' }, 503);

async function boundedJson(message, cap, timeoutMs = 5000) {
  if (Number(message.headers.get('Content-Length')) > cap) return null;
  const reader = message.body?.getReader();
  if (!reader) return null;
  const bytes = new Uint8Array(cap);
  let length = 0;
  let expired = false;
  const deadline = performance.now() + timeoutMs;
  const timer = setTimeout(() => { expired = true; void reader.cancel().catch(() => {}); }, timeoutMs);
  try {
    for (;;) {
      const { value, done } = await reader.read();
      if (done) break;
      if (length + value.byteLength > cap) {
        void reader.cancel().catch(() => {});
        return null;
      }
      bytes.set(value, length);
      length += value.byteLength;
    }
    if (expired || performance.now() >= deadline) return null;
    return JSON.parse(decoder.decode(bytes.subarray(0, length)));
  } catch {
    return null;
  } finally {
    clearTimeout(timer);
    reader.releaseLock();
  }
}

const mediaType = message => message.headers.get('Content-Type')?.split(';')[0].trim().toLowerCase();

async function verify(token, secret) {
  const controller = new AbortController();
  const deadline = performance.now() + VERIFY_TIMEOUT;
  let timer;
  const verification = (async () => {
    try {
      // No retries or idempotency_key reuse: a token is single-use and replay must fail.
      // No visitor IP or other customer data sent to this separate verifier.
      const response = await fetch(VERIFY_URL, {
        method: 'POST',
        redirect: 'manual',
        headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
        body: new URLSearchParams({ secret, response: token }),
        signal: controller.signal,
      });
      if (response.status !== 200 || mediaType(response) !== 'application/json') return 'unavailable';
      const result = await boundedJson(response, 8192);
      if (!result || typeof result.success !== 'boolean') return 'unavailable';
      if (result.success !== true || result.hostname !== HOSTNAME || result.action !== ACTION ||
          typeof result.challenge_ts !== 'string' || result.challenge_ts.length > 40) return 'denied';
      const timestamp = Date.parse(result.challenge_ts);
      if (!Number.isFinite(timestamp) || timestamp > Date.now() || Date.now() - timestamp > 300000) return 'denied';
      return 'verified';
    } catch {
      return 'unavailable';
    }
  })();
  try {
    const result = await Promise.race([verification, new Promise(resolve => {
      timer = setTimeout(() => { controller.abort(); resolve('unavailable'); }, VERIFY_TIMEOUT);
    })]);
    if (performance.now() >= deadline) { controller.abort(); return 'unavailable'; }
    return result;
  } finally {
    clearTimeout(timer);
  }
}

function uuid(bytes) {
  const copy = bytes.slice(0, 16);
  copy[6] = (copy[6] & 15) | 64;
  copy[8] = (copy[8] & 63) | 128;
  const hex = Array.from(copy, byte => byte.toString(16).padStart(2, '0')).join('');
  return hex.slice(0, 8) + '-' + hex.slice(8, 12) + '-' + hex.slice(12, 16) + '-' + hex.slice(16, 20) + '-' + hex.slice(20);
}

async function signedCookie(config, bucket) {
  const now = Math.floor(Date.now() / 1000);
  const day = new Date(now * 1000).toISOString().slice(0, 10);
  const untilMidnight = 86400 - now % 86400;
  const lifetime = Math.min(SESSION_SECONDS, untilMidnight);
  const actor = uuid(new Uint8Array(await crypto.subtle.sign('HMAC', config.actorKey,
    encoder.encode('pourstl-bartender-actor-v1:' + day + ':' + bucket))));
  const claims = { iss: ISSUER, aud: ORIGIN, sub: actor, iat: now, exp: now + lifetime,
    consent: CONSENT, abuse: 'verified' };
  const body = 'v1.' + b64url(encoder.encode(JSON.stringify(claims)));
  const signature = b64url(new Uint8Array(await crypto.subtle.sign('HMAC', config.sessionKey, encoder.encode(body))));
  return COOKIE_NAME + '=' + body + '.' + signature + '; Secure; HttpOnly; SameSite=Strict; Path=/; Max-Age=' + lifetime;
}

export async function issueSession(request, config) {
  const bucket = visitorBucket(request);
  if (!config || !bucket) return unavailable();
  if (mediaType(request) !== 'application/json') return json({ error: 'Expected application/json' }, 415);
  const input = await boundedJson(request, 4096, 3000);
  if (!input || typeof input !== 'object' || Array.isArray(input) || Object.keys(input).length !== 2 ||
      !Object.hasOwn(input, 'consent') || !Object.hasOwn(input, 'turnstileToken') ||
      input.consent !== CONSENT || typeof input.turnstileToken !== 'string' ||
      input.turnstileToken.length === 0 || input.turnstileToken.length > 2048 ||
      !/^[!-~]+$/.test(input.turnstileToken)) return json({ error: 'Invalid request' }, 400);
  const verification = await verify(input.turnstileToken, config.secret);
  if (verification === 'denied') return failed();
  if (verification !== 'verified') return unavailable();
  try {
    return json({ sessionReady: true }, 200, { 'Set-Cookie': await signedCookie(config, bucket) });
  } catch {
    return unavailable();
  }
}
