import { issuerConfig, visitorBucket } from '../../server/bartender-session.js';

const ORIGIN = 'https://pourstl.com';
const WORKER_URL = 'https://assistant.pourstl.com/v1/assistant/turn';
const COOKIE = '__Host-pour_bartender';
const ISSUER = 'pourstl-bartender-session-v1';
const MAX_SESSION_SECONDS = 300;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const B64URL = /^[A-Za-z0-9_-]+$/;
const encoder = new TextEncoder();
const decoder = new TextDecoder('utf-8', { fatal: true });
const REQUEST_CAP = 8192;
const RESPONSE_CAP = 32768;
const utcDay = () => new Date().toISOString().slice(0, 10);

// Everything exported here is shared with bartender-agent.js.
export function json(data, status = 200, extra = {}) {
  return Response.json(data, { status, headers: {
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff',
    ...extra,
  } });
}
export const unavailable = () => json({ error: 'Assistant unavailable' }, 503);
export const badRequest = () => json({ error: 'Invalid request' }, 400);
export const unauthorized = () => json({ error: 'Unauthorized' }, 401);
export const upstreamError = () => json({ error: 'Assistant could not answer' }, 502);

export function exact(value, keys) {
  return value !== null && typeof value === 'object' && !Array.isArray(value) &&
    Object.keys(value).length === keys.length && keys.every(key => Object.hasOwn(value, key));
}

function unbase64url(value) {
  if (typeof value !== 'string' || !B64URL.test(value) || value.length % 4 === 1) throw new Error('Invalid base64url');
  const bytes = Uint8Array.from(atob(value.replace(/-/g, '+').replace(/_/g, '/')), ch => ch.charCodeAt(0));
  const canonical = btoa(String.fromCharCode(...bytes)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
  if (value !== canonical) throw new Error('Noncanonical base64url');
  return bytes;
}

export async function gatewayRuntime(env) {
  if (env.BARTENDER_GATEWAY_ENABLED !== 'true' ||
      typeof env.BAR_ASSISTANT_GATEWAY_TOKEN !== 'string' ||
      !/^[!-~]{32,512}$/.test(env.BAR_ASSISTANT_GATEWAY_TOKEN) ||
      typeof env.BAR_ASSISTANT_SESSION_KEY !== 'string' || env.BAR_ASSISTANT_SESSION_KEY.length !== 43 ||
      env.BAR_ASSISTANT_GATEWAY_TOKEN === env.BAR_ASSISTANT_SESSION_KEY ||
      typeof env.BAR_ASSISTANT_SERVICE?.fetch !== 'function') return null;
  try {
    const keyBytes = unbase64url(env.BAR_ASSISTANT_SESSION_KEY);
    if (keyBytes.byteLength !== 32) return null;
    const key = await crypto.subtle.importKey('raw', keyBytes, { name: 'HMAC', hash: 'SHA-256' }, false, ['verify']);
    return { key, token: env.BAR_ASSISTANT_GATEWAY_TOKEN, service: env.BAR_ASSISTANT_SERVICE };
  } catch {
    return null;
  }
}

export function sameOrigin(request, get, path) {
  const url = new URL(request.url);
  if (url.origin !== ORIGIN || url.pathname !== path || url.search) return false;
  const origin = request.headers.get('Origin');
  const site = request.headers.get('Sec-Fetch-Site');
  return get ? site === 'same-origin' && (origin === null || origin === ORIGIN) :
    origin === ORIGIN && (site === null || site === 'same-origin');
}

export async function session(request, key) {
  // Single host-only cookie; reject duplicates instead of selecting attacker input.
  const cookies = request.headers.get('Cookie') || '';
  if (cookies.length > 8192) return null;
  const values = cookies.split(';').map(value => value.trim()).filter(value => value.startsWith(COOKIE + '='));
  if (values.length !== 1) return null;
  const token = values[0].slice(COOKIE.length + 1);
  if (token.length > 1024) return null;
  try {
    const parts = token.split('.');
    if (parts.length !== 3 || parts[0] !== 'v1' || parts[2].length !== 43) return null;
    const signature = unbase64url(parts[2]);
    if (signature.byteLength !== 32 ||
      !await crypto.subtle.verify('HMAC', key, signature, encoder.encode('v1.' + parts[1]))) return null;
    const claims = JSON.parse(decoder.decode(unbase64url(parts[1])));
    const now = Math.floor(Date.now() / 1000);
    if (!exact(claims, ['iss', 'aud', 'sub', 'iat', 'exp', 'consent', 'abuse']) ||
        claims.iss !== ISSUER || claims.aud !== ORIGIN ||
        typeof claims.sub !== 'string' || !UUID.test(claims.sub) ||
        !Number.isSafeInteger(claims.iat) || !Number.isSafeInteger(claims.exp) ||
        claims.iat > now || claims.exp <= now || claims.exp <= claims.iat ||
        claims.exp - claims.iat > MAX_SESSION_SECONDS ||
        claims.consent !== 'cloud-bartender-v1' || claims.abuse !== 'verified') return null;
    return { actor: claims.sub.toLowerCase(), exp: claims.exp };
  } catch {
    return null;
  }
}

// Client UUID is an idempotency key, not an identity or a trusted Worker request ID.
// Derive the downstream UUID from verified actor + original UTC day + client key.
// Key rotation must not silently reset durable replay protection.
async function downstreamId(actor, day, clientId) {
  const data = encoder.encode('request:v1:' + actor + ':' + day + ':' + clientId.toLowerCase());
  const bytes = new Uint8Array(await crypto.subtle.digest('SHA-256', data)).slice(0, 16);
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  const hex = Array.from(bytes, byte => byte.toString(16).padStart(2, '0')).join('');
  return hex.slice(0, 8) + '-' + hex.slice(8, 12) + '-' + hex.slice(12, 16) + '-' + hex.slice(16, 20) + '-' + hex.slice(20);
}

async function readJson(message, cap) {
  const reader = message.body?.getReader();
  if (!reader) throw new Error('Invalid body');
  const bytes = new Uint8Array(cap);
  let length = 0;
  try {
    for (;;) {
      const { value, done } = await reader.read();
      if (done) break;
      if (length + value.byteLength > cap) {
        void reader.cancel().catch(() => {});
        return { oversized: true };
      }
      bytes.set(value, length);
      length += value.byteLength;
    }
    return { value: JSON.parse(decoder.decode(bytes.subarray(0, length))) };
  } finally {
    reader.releaseLock();
  }
}

function mediaType(message) {
  return message.headers.get('Content-Type')?.split(';')[0].trim().toLowerCase();
}

// Read a JSON request of at most cap bytes: { value } or the refusal to return.
export async function readInput(request, cap) {
  if (mediaType(request) !== 'application/json') return { refusal: json({ error: 'Expected application/json' }, 415) };
  const tooLarge = () => ({ refusal: json({ error: 'Request too large' }, 413) });
  if (Number(request.headers.get('Content-Length')) > cap) return tooLarge();
  try {
    const parsed = await readJson(request, cap);
    return parsed.oversized ? tooLarge() : { value: parsed.value };
  } catch {
    return { refusal: badRequest() };
  }
}

export const validIdentifiers = input => typeof input.requestId === 'string' && UUID.test(input.requestId) &&
  input.requestDay === utcDay();

export const validAnswer = answer => typeof answer === 'string' && Boolean(answer.trim()) &&
  answer.length <= 4000 && encoder.encode(answer).length <= 16000 &&
  !/[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f\u202a-\u202e\u2066-\u2069]/u.test(answer);

// Ask the private Worker: { value } or the error to return.
export async function callWorker(config, verified, input, { url, body, timeoutMs, cap }) {
  if (verified.exp <= Math.floor(Date.now() / 1000)) return { refusal: unauthorized() };
  const id = await downstreamId(verified.actor, input.requestDay, input.requestId);
  // Construct all headers afresh; never copy customer headers, cookies, or auth.
  const response = await config.service.fetch(url, {
    method: 'POST',
    redirect: 'manual',
    headers: {
      'Content-Type': 'application/json',
      Authorization: 'Bearer ' + config.token,
      'X-Pour-Actor-ID': verified.actor,
      'X-Pour-Request-ID': id,
      'X-Pour-Request-Day': input.requestDay,
    },
    body,
    signal: AbortSignal.timeout(timeoutMs),
  });
  if (response.status === 400) return { refusal: badRequest() };
  if (response.status === 503) return { refusal: unavailable() };
  if (response.status === 504) return { refusal: json({ error: 'Assistant unavailable' }, 504) };
  if (response.status !== 200 || mediaType(response) !== 'application/json') return { refusal: upstreamError() };
  const parsed = await readJson(response, cap);
  return parsed.oversized ? { refusal: upstreamError() } : { value: parsed.value };
}

export async function onRequest(context) {
  const { request, env } = context;
  const get = request.method === 'GET';
  if (!get && request.method !== 'POST') return json({ error: 'Method not allowed' }, 405, { Allow: 'GET, POST' });
  if (!sameOrigin(request, get, '/api/bartender')) return json({ error: 'Forbidden' }, 403);

  const config = await gatewayRuntime(env);
  const verified = config && await session(request, config.key);
  if (get) {
    const ready = Boolean(config && verified);
    if (!ready && config && visitorBucket(request)) {
      const issuer = await issuerConfig(env);
      if (issuer) return json({ enabled: false, sessionReady: false, challengeReady: true, sitekey: issuer.sitekey });
    }
    return json({ enabled: ready, sessionReady: ready });
  }
  if (!config) return unavailable();
  if (!verified) return unauthorized();

  const { value: input, refusal } = await readInput(request, REQUEST_CAP);
  if (refusal) return refusal;
  if (!exact(input, ['question', 'conversationId', 'requestId', 'requestDay']) ||
      typeof input.question !== 'string' || !input.question.trim() || input.question.length > 2000 ||
      /[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/u.test(input.question) ||
      typeof input.conversationId !== 'string' || !UUID.test(input.conversationId) ||
      !validIdentifiers(input)) return badRequest();
  const body = JSON.stringify({ question: input.question.trim(), conversationId: input.conversationId.toLowerCase() });
  if (encoder.encode(body).byteLength > REQUEST_CAP) return json({ error: 'Request too large' }, 413);

  try {
    const reply = await callWorker(config, verified, input, { url: WORKER_URL, body, timeoutMs: 10000, cap: RESPONSE_CAP });
    if (reply.refusal) return reply.refusal;
    if (!exact(reply.value, ['answer']) || !validAnswer(reply.value.answer)) return upstreamError();
    return json({ answer: reply.value.answer });
  } catch {
    // Never emit raw provider, session, or credential details.
    return upstreamError();
  }
}
