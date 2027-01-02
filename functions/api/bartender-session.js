import { gatewayRuntime } from './bartender.js';
import { issuerConfig, issueSession } from '../../server/bartender-session.js';

function json(data, status, extra = {}) {
  return Response.json(data, { status, headers: {
    'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff', ...extra,
  } });
}

export async function onRequest({ request, env }) {
  if (request.method !== 'POST') return json({ error: 'Method not allowed' }, 405, { Allow: 'POST' });
  const url = new URL(request.url);
  const site = request.headers.get('Sec-Fetch-Site');
  if (url.origin !== 'https://pourstl.com' || url.pathname !== '/api/bartender-session' ||
      url.search || request.headers.get('Origin') !== url.origin || (site !== null && site !== 'same-origin')) {
    return json({ error: 'Forbidden' }, 403);
  }
  // No session mint if the existing inference gateway itself is unavailable.
  if (!await gatewayRuntime(env)) return json({ error: 'Assistant unavailable' }, 503);
  return issueSession(request, await issuerConfig(env));
}
