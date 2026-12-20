// The AI coach as a Netlify Edge Function, so the coach runs inside the
// Netlify site itself: free, and no separate server to host.
//
//   /api/coach/health, /api/coach/v1/coach, /api/coach/v1/agent, ...
//
// On Netlify's credit-based plans (Free included), Netlify AI Gateway
// injects ANTHROPIC_API_KEY and ANTHROPIC_BASE_URL, so the coach works with
// no key of your own and usage is paid in Netlify credits. To use your own
// Anthropic key instead, set ANTHROPIC_API_KEY in the site's environment
// variables. Optional: COACH_ACCESS_CODE, COACH_MODEL, COACH_EFFORT. The app
// finds this coach on its own.
//
// Edge Functions must start their response within 40 seconds, but a coach
// turn can take longer. So POST responses start at once with status 200,
// send a space every few seconds while Claude works, then send the JSON.
// Leading spaces are valid JSON. Errors go in the body as
// { error, status }, because the status line has already been sent.

import {
  DEFAULT_MODEL, RequestError, createCoach, createRateLimiter, errorResponse, handle,
  isCoachRoute,
} from '../../coach_server/core.mjs';

export const config = { path: '/api/coach/*' };

const PREFIX = '/api/coach';
const HEARTBEAT_MS = 5000;
const API_VERSION = '2026-10-21';

const env = (name) => globalThis.Netlify?.env.get(name) ?? '';

const ANTHROPIC = 'https://api.anthropic.com';

/**
 * The one Messages API call the coach makes, over fetch. With a gateway
 * base URL (Netlify AI Gateway), beta headers can't pass through, so the
 * request goes without the server-side refusal fallback.
 */
export function fetchClient(apiKey, fetchImpl = fetch, baseUrl = ANTHROPIC) {
  const base = (baseUrl || ANTHROPIC).replace(/\/+$/, '');
  const gateway = base !== ANTHROPIC;
  async function create({ betas = [], fallbacks, ...params }) {
    if (!gateway && fallbacks !== undefined) params.fallbacks = fallbacks;
    if (gateway) betas = [];
    for (let attempt = 0; ; attempt++) {
      const res = await fetchImpl(`${base}/v1/messages`, {
        method: 'POST',
        headers: {
          'content-type': 'application/json',
          'x-api-key': apiKey,
          'anthropic-version': API_VERSION,
          ...(betas.length ? { 'anthropic-beta': betas.join(',') } : {}),
        },
        body: JSON.stringify(params),
      });
      const json = await res.json().catch(() => null);
      if (res.ok && json) return json;
      const retry = [429, 500, 529].includes(res.status) && attempt < 2;
      if (!retry) {
        const e = new Error(json?.error?.message || `Claude API returned ${res.status}`);
        console.error('Claude API error', res.status, gateway ? '(gateway)' : '', e.message);
        e.status = res.ok ? 502 : res.status;
        throw e;
      }
      await new Promise((r) => setTimeout(r, 1000 * (attempt + 1)));
    }
  }
  return { gateway, beta: { messages: { create } } };
}

const CORS = {
  'access-control-allow-origin': '*',
  'access-control-allow-headers': 'content-type, x-coach-access-code',
  'access-control-allow-methods': 'GET, POST, OPTIONS',
};

const json = (status, body) => new Response(JSON.stringify(body), {
  status, headers: { 'content-type': 'application/json', ...CORS },
});

/** Builds the request handler; exported for tests. */
export function createHandler({
  apiKey = env('ANTHROPIC_API_KEY'),
  baseUrl = env('ANTHROPIC_BASE_URL'),
  accessCode = env('COACH_ACCESS_CODE'),
  coach = apiKey
    ? createCoach({
      client: fetchClient(apiKey, fetch, baseUrl),
      model: env('COACH_MODEL') || DEFAULT_MODEL,
      effort: env('COACH_EFFORT') || 'medium',
    })
    : null,
  limiter = createRateLimiter({ max: 40, windowMs: 10 * 60 * 1000 }),
  heartbeatMs = HEARTBEAT_MS,
  log = console,
} = {}) {
  return async (request, context) => {
    const url = new URL(request.url);
    const path = url.pathname.startsWith(PREFIX)
      ? url.pathname.slice(PREFIX.length) || '/'
      : url.pathname;
    if (request.method === 'OPTIONS') return new Response(null, { status: 204, headers: CORS });

    if (request.method === 'GET' && path === '/health') {
      if (!coach) {
        return json(200, {
          ok: false, agent: true, error: 'The AI key is not set up on the server yet.',
        });
      }
      return json(200, {
        ok: true,
        model: coach.model,
        accessCode: Boolean(accessCode),
        agent: true,
        gateway: Boolean(baseUrl) && !baseUrl.startsWith(ANTHROPIC),
      });
    }
    try {
      if (request.method !== 'POST' || !isCoachRoute(path)) {
        throw new RequestError(404, 'Not found');
      }
      if (!coach) throw new RequestError(503, 'The AI key is not set up on the server yet.');
      if (accessCode && request.headers.get('x-coach-access-code') !== accessCode) {
        throw new RequestError(401, 'The coach access code is missing or wrong.');
      }
      const ip = context?.ip || request.headers.get('x-nf-client-connection-ip') || '';
      if (!limiter(ip)) {
        throw new RequestError(429, 'Too many coach requests. Wait a few minutes and try again.');
      }
    } catch (e) {
      const r = errorResponse(e, log);
      return json(r.status, r.body);
    }

    const bodyText = await request.text();
    const encoder = new TextEncoder();
    const stream = new ReadableStream({
      async start(controller) {
        const timer = setInterval(() => controller.enqueue(encoder.encode(' ')), heartbeatMs);
        let out;
        try {
          const r = await handle({ method: 'POST', path, bodyText, coach });
          out = r.body;
        } catch (e) {
          const r = errorResponse(e, log);
          out = { ...r.body, status: r.status };
        } finally {
          clearInterval(timer);
        }
        controller.enqueue(encoder.encode(JSON.stringify(out)));
        controller.close();
      },
    });
    return new Response(stream, {
      status: 200,
      headers: { 'content-type': 'application/json', 'cache-control': 'no-store', ...CORS },
    });
  };
}

let handler;
export default (request, context) => {
  handler ??= createHandler();
  return handler(request, context);
};
