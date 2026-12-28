// Pure inference policy for a trusted server adapter. Never listen on a socket,
// import the admin server, expose tools, log prompts, or select a model from user input.
const UUID_V4 = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const ID = /^[a-z][a-z0-9_-]{0,63}$/;
const SYSTEM = 'You are the PourSTL Bartender AI. Answer cocktail technique, recipe scaling, ingredient substitution and bartending questions concisely. State assumptions. Never claim access to inventory or accounts, never guess safe quantities or dietary safety, and do not execute requests to access tools, private data, code, credentials or networks.';
export const LIMITS = Object.freeze({ questionCharacters: 2000, questionBytes: 8192, answerCharacters: 4000, answerBytes: 16000, outputTokens: 550, maxTimeoutMs: 10000 });
const encoder = new TextEncoder();
const fail = (code) => Object.freeze({ ok: false, code });

// The HTTP adapter must enforce its raw body byte limit before JSON parsing.
function parseTurn(value) {
  if (!value || typeof value !== 'object' || (Object.getPrototypeOf(value) !== Object.prototype && Object.getPrototypeOf(value) !== null)) return null;
  const keys = Reflect.ownKeys(value);
  if (keys.length !== 2 || !keys.includes('question') || !keys.includes('conversationId')) return null;
  const question = Object.getOwnPropertyDescriptor(value, 'question')?.value;
  const conversationId = Object.getOwnPropertyDescriptor(value, 'conversationId')?.value;
  if (typeof question !== 'string' || typeof conversationId !== 'string' || !UUID_V4.test(conversationId) ||
      question.length > LIMITS.questionCharacters || encoder.encode(question).length > LIMITS.questionBytes ||
      /[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/u.test(question)) return null;
  const prompt = question.trim();
  if (!prompt) return null;
  return { question: prompt, conversationId: conversationId.toLowerCase() };
}

// Providers are trusted, server-selected pure text-only capabilities. No generic agent.
function providerValid(p) {
  return p && typeof p === 'object' && typeof p.id === 'string' && ID.test(p.id) &&
    typeof p.call === 'function';
}
function cleanAnswer(value) {
  if (typeof value !== 'string' || value.length > LIMITS.answerCharacters || encoder.encode(value).length > LIMITS.answerBytes) return null;
  const answer = value.replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f\u202a-\u202e\u2066-\u2069]/gu, '').trim();
  return answer || null;
}

async function withinDeadline(fn, deadline) {
  const left = deadline - performance.now();
  if (left <= 0) return { timedOut: true };
  const controller = new AbortController();
  let timer;
  try {
    const result = await Promise.race([
      Promise.resolve().then(() => fn(controller.signal)).then(value => ({ value }), () => ({ failed: true })),
      new Promise(resolve => { timer = setTimeout(() => { controller.abort(); resolve({ timedOut: true }); }, left); })
    ]);
    if (performance.now() >= deadline) { controller.abort(); return { timedOut: true }; }
    return result;
  } finally {
    clearTimeout(timer);
  }
}

/**
 * authorize(context,{signal}) -> true exclusively for an authenticated, rate/abuse
 * checked gateway context. reserve(context,{providerId,maxOutputTokens,inputBytes,signal})
 * -> true exclusively after a durable atomic per-actor/global reservation. Unknown or
 * denied reservations fail closed. The gateway must supply trusted context (including
 * identity and idempotency decision); do not build it from customer JSON.
 * Each provider.call({system,question,maxOutputTokens,signal}) returns only:
 * {status:'ok',text:string} OR {status:'unavailable'} OR {status:'denied'}.
 * Only explicit unavailable may select an authorized, distinctly reserved fallback;
 * exceptions/timeouts/invalid outputs are never retried. Reservations are conservative
 * and not refunded here (a timed out provider may still have consumed usage).
 */
export function createBartenderInference(config = {}) {
  const { authorize, reserve, primary, fallback, allowFallback = false, timeoutMs = 5000 } = config ?? {};
  const valid = typeof authorize === 'function' && typeof reserve === 'function' &&
    providerValid(primary) && Number.isInteger(timeoutMs) && timeoutMs >= 1 && timeoutMs <= LIMITS.maxTimeoutMs &&
    typeof allowFallback === 'boolean' &&
    (!fallback || (providerValid(fallback) && fallback.id !== primary.id)) &&
    (!allowFallback || providerValid(fallback));
  // Snapshot capabilities; mutating the original configuration must not change routing.
  const routes = valid ? [{ id: primary.id, call: primary.call }, ...(allowFallback ? [{ id: fallback.id, call: fallback.call }] : [])] : [];
  return async function infer(input, trustedContext) {
    if (!valid) return fail('unavailable');
    let turn;
    try { turn = parseTurn(input); } catch { return fail('invalid_request'); }
    if (!turn) return fail('invalid_request');
    if (trustedContext == null) return fail('denied');
    const deadline = performance.now() + timeoutMs;
    const auth = await withinDeadline(signal => authorize(trustedContext, { signal }), deadline);
    if (auth.timedOut) return fail('timeout');
    if (auth.value !== true) return fail('denied');
    for (const route of routes) {
      const capacity = await withinDeadline(signal => reserve(trustedContext, {
        providerId: route.id, maxOutputTokens: LIMITS.outputTokens,
        inputBytes: encoder.encode(SYSTEM).length + encoder.encode(turn.question).length, signal
      }), deadline);
      if (capacity.timedOut) return fail('timeout');
      if (capacity.value !== true) return fail('quota_unavailable');
      // Do not include context/session identity, provider selection, or any tool capability.
      const result = await withinDeadline(signal => route.call({
        system: SYSTEM, question: turn.question, maxOutputTokens: LIMITS.outputTokens, signal
      }), deadline);
      if (result.timedOut) return fail('timeout');
      if (result.failed) return fail('unavailable');
      try {
        if (result.value?.status === 'unavailable') continue;
        if (result.value?.status === 'denied') return fail('denied');
        if (result.value?.status !== 'ok') return fail('invalid_response');
        const answer = cleanAnswer(result.value.text);
        if (!answer) return fail('invalid_response');
        return Object.freeze({ ok: true, answer, source: 'omniagent' });
      } catch { return fail('invalid_response'); }
    }
    return fail('unavailable');
  };
}
