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

import { AGENT_START_MARKER, parseSnapshot, runAgent } from './agent.mjs';
import { RequestError } from './errors.mjs';
import {
  ADVISOR_SCHEMA, BOARDROOM_SCHEMA, FEEDBACK_SCHEMA, START_MARKER, systemPrompt,
} from './prompts.mjs';

const LIMITS = {
  bodyBytes: 400_000,
  caseChars: 40_000,
  turns: 60,
  turnChars: 4_000,
};

export { RequestError };

/** Validates and normalises the turns sent by the app. */
export function parseTurns(raw) {
  if (!Array.isArray(raw)) throw new RequestError(400, 'turns must be a list');
  if (raw.length > LIMITS.turns) {
    throw new RequestError(413, 'This conversation is too long. Start a new one.');
  }
  return raw.map((t) => {
    if (!t || (t.role !== 'coach' && t.role !== 'student') || typeof t.text !== 'string') {
      throw new RequestError(400, 'Each turn needs a role (coach or student) and text');
    }
    return { role: t.role, text: t.text.slice(0, LIMITS.turnChars) };
  });
}

/**
 * Converts app turns to Messages API messages: the conversation must start
 * with a user turn, and consecutive turns from the same side are merged.
 */
export function toMessages(turns, startMarker) {
  const messages = [];
  const push = (role, text) => {
    const last = messages[messages.length - 1];
    if (last && last.role === role) last.content += `\n\n${text}`;
    else messages.push({ role, content: text });
  };
  if (turns.length === 0 || turns[0].role === 'coach') push('user', startMarker);
  for (const t of turns) {
    if (t.text.trim()) push(t.role === 'student' ? 'user' : 'assistant', t.text);
  }
  if (messages[messages.length - 1].role === 'assistant') {
    push('user', '(Continue.)');
  }
  return messages;
}

function textOf(response) {
  return response.content
    .filter((b) => b.type === 'text')
    .map((b) => b.text)
    .join('')
    .trim();
}

export function createCoach({
  client = new Anthropic(),
  model = process.env.COACH_MODEL || 'claude-sonnet-5-5',
  effort = process.env.COACH_EFFORT || 'medium',
} = {}) {
  async function call({ system, messages, maxTokens, format, tools }) {
    const response = await client.beta.messages.create({
      model,
      max_tokens: maxTokens,
      system,
      messages,
      ...(tools ? { tools } : {}),
      thinking: { type: 'adaptive' },
      output_config: { effort, ...(format ? { format } : {}) },
      // Cache the system prompt and case record across the turns of a
      // conversation.
      cache_control: { type: 'ephemeral' },
      // If a safety classifier declines, let the API retry on its
      // recommended fallback model instead of failing the turn.
      betas: ['server-side-fallback-2026-07-01'],
      fallbacks: 'default',
    });
    if (response.stop_reason === 'refusal') {
      throw new RequestError(422,
        'The coach could not respond to that. Try rephrasing your answer.');
    }
    if (response.stop_reason === 'max_tokens' && !textOf(response)) {
      throw new RequestError(502, 'The coach ran out of room. Please try again.');
    }
    return response;
  }

  return {
    model,
    async reply({ mode, caseContext, turns }) {
      if (!['debrief', 'interview', 'boardroom'].includes(mode)) {
        throw new RequestError(400, 'mode must be debrief, interview or boardroom');
      }
      const response = await call({
        system: systemPrompt(mode, caseContext),
        messages: toMessages(turns, START_MARKER[mode]),
        maxTokens: 8000,
      });
      const reply = textOf(response);
      if (!reply) throw new RequestError(502, 'The coach returned an empty reply.');
      return { reply };
    },

    async feedback({ mode = 'interview', caseContext, turns }) {
      if (mode !== 'interview' && mode !== 'boardroom') {
        throw new RequestError(400, 'mode must be interview or boardroom');
      }
      const board = mode === 'boardroom';
      if (!turns.some((t) => t.role === 'student' && t.text.trim())) {
        throw new RequestError(400, board
          ? 'Answer at least one board question first.'
          : 'Answer at least one interview question first.');
      }
      const transcript = turns
        .map((t) => `${t.role === 'coach' ? (board ? 'Board' : 'Interviewer') : (board ? 'Student CEO' : 'Candidate')}: ${t.text}`)
        .join('\n\n');
      const response = await call({
        system: systemPrompt(board ? 'boardroomFeedback' : 'feedback', caseContext),
        messages: [{
          role: 'user',
          content: `<transcript>\n${transcript}\n</transcript>\n\n${board ? 'Assess how the student defended their decisions.' : 'Assess the candidate.'}`,
        }],
        maxTokens: 12000,
        format: { type: 'json_schema', schema: board ? BOARDROOM_SCHEMA : FEEDBACK_SCHEMA },
      });
      try {
        return { feedback: JSON.parse(textOf(response)) };
      } catch {
        throw new RequestError(502, 'The coach returned feedback in an unexpected format.');
      }
    },

    async roundAdvice({ caseContext, round }) {
      const n = Number(round);
      if (!Number.isInteger(n) || n < 1 || n > 24) {
        throw new RequestError(400, 'round must be a round number');
      }
      const response = await call({
        system: systemPrompt('advisor', caseContext),
        messages: [{
          role: 'user',
          content: `Advise the student on round ${n} of the case record.`,
        }],
        maxTokens: 12000,
        format: { type: 'json_schema', schema: ADVISOR_SCHEMA },
      });
      try {
        return { advice: JSON.parse(textOf(response)) };
      } catch {
        throw new RequestError(502, 'The advisor returned an unexpected format.');
      }
    },

    async agent({ learner, turns }) {
      return runAgent({
        call,
        snapshot: learner,
        messages: toMessages(turns, AGENT_START_MARKER),
      });
    },
  };
}

/** Fixed-window request counter per client address. */
export function createRateLimiter({ max, windowMs, now = Date.now }) {
  const hits = new Map();
  return (key) => {
    const t = now();
    const entry = hits.get(key);
    if (!entry || t - entry.start >= windowMs) {
      hits.set(key, { start: t, count: 1 });
      if (hits.size > 10_000) hits.clear();
      return true;
    }
    entry.count += 1;
    return entry.count <= max;
  };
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
        send(200, {
          ok: true, model: coach.model, accessCode: Boolean(accessCode), agent: true,
        });
        return;
      }
      const isReply = url.pathname === '/v1/coach';
      const isFeedback = url.pathname === '/v1/coach/feedback';
      const isAgent = url.pathname === '/v1/agent';
      const isRound = url.pathname === '/v1/coach/round';
      if (req.method !== 'POST' || (!isReply && !isFeedback && !isAgent && !isRound)) {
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

      let body;
      try {
        body = JSON.parse(await readBody(req));
      } catch (e) {
        if (e instanceof RequestError) throw e;
        throw new RequestError(400, 'Body must be JSON');
      }
      const turns = parseTurns(body.turns ?? []);
      if (isAgent) {
        const learner = parseSnapshot(body.learner);
        send(200, await coach.agent({ learner, turns }));
        return;
      }
      const caseContext = String(body.caseContext || '').slice(0, LIMITS.caseChars);
      if (!caseContext.trim()) throw new RequestError(400, 'caseContext is required');

      if (isRound) {
        send(200, await coach.roundAdvice({ caseContext, round: body.round }));
        return;
      }
      const result = isReply
        ? await coach.reply({ mode: body.mode, caseContext, turns })
        : await coach.feedback({ mode: body.mode, caseContext, turns });
      send(200, result);
    } catch (e) {
      if (e instanceof RequestError) {
        send(e.status, { error: e.message });
      } else if (e instanceof Anthropic.RateLimitError) {
        send(429, { error: 'The coach is busy right now. Try again in a minute.' });
      } else if (e instanceof Anthropic.AuthenticationError) {
        log.error('Anthropic rejected the API key', e.message);
        send(502, { error: 'The coach server is not configured correctly.' });
      } else if (e instanceof Anthropic.APIError) {
        log.error('Anthropic API error', e.status, e.message);
        send(502, { error: 'The coach is unavailable right now. Try again shortly.' });
      } else {
        log.error(e);
        send(500, { error: 'Unexpected coach server error.' });
      }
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
