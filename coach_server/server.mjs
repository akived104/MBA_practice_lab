// MBA Practice Lab coach server.
//
// A small proxy between the app and the Claude API. The Anthropic API key
// stays here, the system prompts are fixed, and request sizes are capped,
// so the endpoint can only be used for case coaching.
//
//   POST /v1/coach           { mode: "debrief" | "interview" | "boardroom",
//                              caseContext, turns } -> { reply }
//   POST /v1/coach/feedback  { mode?: "interview" | "boardroom", caseContext, turns }
//                            -> { feedback }
//   POST /v1/coach/round     { caseContext, round } -> { advice }
//                            The round advisor (analyst, decision evaluation,
//                            market intelligence) for one round.
//   POST /v1/agent           { learner, turns } -> { reply, actions, looked }
//                            The practice coach agent (see agent.mjs).
//   GET  /health             -> { ok, model, agent }
//
// turns: [{ role: "coach" | "student", text }]

import http from 'node:http';
import { pathToFileURL } from 'node:url';
import Anthropic from '@anthropic-ai/sdk';

import {
  DEFAULT_MODEL, LIMITS, RequestError, createCoach as createCoreCoach,
  createRateLimiter, errorResponse, handle, isCoachRoute, parseTurns, toMessages,
} from './core.mjs';

export { RequestError, createRateLimiter, parseTurns, toMessages };

export function createCoach({
  client = new Anthropic(),
  model = process.env.COACH_MODEL || DEFAULT_MODEL,
  effort = process.env.COACH_EFFORT || 'medium',
} = {}) {
  return createCoreCoach({ client, model, effort });
}

function readBody(req) {
  return new Promise((resolve, reject) => {
    let size = 0;
    const chunks = [];
    req.on('data', (c) => {
      size += c.length;
      if (size > LIMITS.bodyBytes) {
        reject(new RequestError(413, 'Request too large'));
        req.destroy();
      } else {
        chunks.push(c);
      }
    });
    req.on('end', () => resolve(Buffer.concat(chunks).toString('utf8')));
    req.on('error', reject);
  });
}

export function createServer({
  coach = createCoach(),
  accessCode = process.env.COACH_ACCESS_CODE || '',
  allowedOrigins = (process.env.ALLOWED_ORIGINS || '*').split(',').map((s) => s.trim()),
  limiter = createRateLimiter({
    max: Number(process.env.RATE_LIMIT_PER_10_MIN || 40),
    windowMs: 10 * 60 * 1000,
  }),
  log = console,
} = {}) {
  return http.createServer(async (req, res) => {
    const origin = req.headers.origin;
    const cors = {};
    if (allowedOrigins.includes('*')) {
      cors['access-control-allow-origin'] = '*';
    } else if (origin && allowedOrigins.includes(origin)) {
      cors['access-control-allow-origin'] = origin;
      cors.vary = 'Origin';
    }
    cors['access-control-allow-headers'] = 'content-type, x-coach-access-code';
    cors['access-control-allow-methods'] = 'GET, POST, OPTIONS';

    const send = (status, body) => {
      res.writeHead(status, { 'content-type': 'application/json', ...cors });
      res.end(JSON.stringify(body));
    };

    try {
      const url = new URL(req.url, 'http://localhost');
      if (req.method === 'OPTIONS') {
        res.writeHead(204, cors);
        res.end();
        return;
      }
      if (req.method === 'GET' && url.pathname === '/health') {
        const r = await handle({ method: 'GET', path: '/health', bodyText: '', coach });
        send(200, { ...r.body, accessCode: Boolean(accessCode) });
        return;
      }
      if (req.method !== 'POST' || !isCoachRoute(url.pathname)) {
        throw new RequestError(404, 'Not found');
      }
      if (accessCode && req.headers['x-coach-access-code'] !== accessCode) {
        throw new RequestError(401, 'The coach access code is missing or wrong.');
      }
      const ip = (req.headers['x-forwarded-for'] || req.socket.remoteAddress || '')
        .toString().split(',')[0].trim();
      if (!limiter(ip)) {
        throw new RequestError(429, 'Too many coach requests. Wait a few minutes and try again.');
      }
      const bodyText = await readBody(req);
      const r = await handle({ method: 'POST', path: url.pathname, bodyText, coach });
      send(r.status, r.body);
    } catch (e) {
      const r = errorResponse(e, log);
      send(r.status, r.body);
    }
  });
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  if (!process.env.ANTHROPIC_API_KEY) {
    console.error('Set ANTHROPIC_API_KEY before starting the coach server.');
    process.exit(1);
  }
  const port = Number(process.env.PORT || 8787);
  createServer().listen(port, () => {
    console.log(`Coach server listening on port ${port}`);
  });
}
