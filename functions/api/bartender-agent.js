import {
  badRequest, callWorker, exact, gatewayRuntime, json, readInput, sameOrigin, session, unauthorized, unavailable,
  upstreamError, validAnswer, validIdentifiers,
} from './bartender.js';

// OmniAgent acting on the visitor's own bar. Unlike /api/bartender, a request
// here carries names from My Bar, so it has its own switch and its own consent.
// The reply is an answer or a list of tools for the page to run; nothing is
// run or kept here.
const PATH = '/api/bartender-agent';
const WORKER_URL = 'https://assistant.pourstl.com/v1/assistant/agent';
const CONSENT = 'bar-agent-v1';
const REQUEST_CAP = 33792;
const RESPONSE_CAP = 65536;
const MAX_CALLS = 6;

const isObject = value => value !== null && typeof value === 'object' && !Array.isArray(value);
const validCall = call => exact(call, ['name', 'input']) && typeof call.name === 'string' &&
  /^[a-z_]{1,40}$/.test(call.name) && isObject(call.input);
const validCalls = calls => Array.isArray(calls) && calls.length >= 1 && calls.length <= MAX_CALLS && calls.every(validCall);

export async function onRequest({ request, env }) {
  const get = request.method === 'GET';
  if (!get && request.method !== 'POST') return json({ error: 'Method not allowed' }, 405, { Allow: 'GET, POST' });
  if (!sameOrigin(request, get, PATH)) return json({ error: 'Forbidden' }, 403);

  const config = env.BARTENDER_AGENT_ENABLED === 'true' ? await gatewayRuntime(env) : null;
  if (get) return json({ agent: Boolean(config) });
  if (!config) return unavailable();
  const verified = await session(request, config.key);
  if (!verified) return unauthorized();

  const { value: input, refusal } = await readInput(request, REQUEST_CAP);
  if (refusal) return refusal;
  if (!exact(input, ['consent', 'requestId', 'requestDay', 'turn']) || input.consent !== CONSENT ||
      !validIdentifiers(input) || !isObject(input.turn)) return badRequest();

  try {
    // The Worker checks the turn itself in full and answers 400 when it is malformed.
    const reply = await callWorker(config, verified, input, {
      url: WORKER_URL, body: JSON.stringify(input.turn), timeoutMs: 17000, cap: RESPONSE_CAP,
    });
    if (reply.refusal) return reply.refusal;
    if (exact(reply.value, ['answer']) && validAnswer(reply.value.answer)) return json({ answer: reply.value.answer });
    if (exact(reply.value, ['calls']) && validCalls(reply.value.calls)) return json({ calls: reply.value.calls });
    return upstreamError();
  } catch {
    // Never emit raw provider, session, or credential details.
    return upstreamError();
  }
}
