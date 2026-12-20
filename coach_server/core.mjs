// Platform-neutral core of the coach server: request validation, the Claude
// calls and routing. server.mjs wraps it in a Node http server (Render,
// Docker); netlify/edge-functions/coach.mjs wraps it in a Netlify Edge
// Function. No Node-only APIs here.

import { AGENT_START_MARKER, parseSnapshot, runAgent } from './agent.mjs';
import { RequestError } from './errors.mjs';
import {
  ADVISOR_SCHEMA, BOARDROOM_SCHEMA, FEEDBACK_SCHEMA, START_MARKER, systemPrompt,
} from './prompts.mjs';

export { RequestError };

export const LIMITS = {
  bodyBytes: 400_000,
  caseChars: 40_000,
  turns: 60,
  turnChars: 4_000,
};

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

export const DEFAULT_MODEL = 'claude-sonnet-5-5';

export function createCoach({ client, model = DEFAULT_MODEL, effort = 'medium' }) {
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

const ROUTES = new Set(['/v1/coach', '/v1/coach/feedback', '/v1/coach/round', '/v1/agent']);

/** True for a path that takes a POST and calls Claude. */
export function isCoachRoute(path) {
  return ROUTES.has(path);
}

/**
 * Turns an error into a status and a message that is safe to show the
 * student. Errors from the Anthropic SDK or the fetch client carry the API's
 * HTTP status.
 */
export function errorResponse(e, log = console) {
  if (e instanceof RequestError) return { status: e.status, body: { error: e.message } };
  const status = typeof e?.status === 'number' ? e.status : undefined;
  if (status === 429 || status === 529) {
    return { status: 429, body: { error: 'The coach is busy right now. Try again in a minute.' } };
  }
  if (status === 401 || status === 403) {
    log.error('Anthropic rejected the API key', e.message);
    return { status: 502, body: { error: 'The coach server is not configured correctly.' } };
  }
  if (status !== undefined) {
    log.error('Anthropic API error', status, e.message);
    return { status: 502, body: { error: 'The coach is unavailable right now. Try again shortly.' } };
  }
  log.error(e);
  return { status: 500, body: { error: 'Unexpected coach server error.' } };
}

/**
 * Handles one request. Returns { status, body } for GET /health and the
 * POST routes; the caller checks the access code, rate limit and body size
 * first. Throws RequestError for bad requests.
 */
export async function handle({ method, path, bodyText, coach }) {
  if (method === 'GET' && path === '/health') {
    return { status: 200, body: { ok: true, model: coach.model, agent: true } };
  }
  if (method !== 'POST' || !isCoachRoute(path)) throw new RequestError(404, 'Not found');
  if (bodyText.length > LIMITS.bodyBytes) throw new RequestError(413, 'Request too large');
  let body;
  try {
    body = JSON.parse(bodyText);
  } catch {
    throw new RequestError(400, 'Body must be JSON');
  }
  const turns = parseTurns(body.turns ?? []);
  if (path === '/v1/agent') {
    const learner = parseSnapshot(body.learner);
    return { status: 200, body: await coach.agent({ learner, turns }) };
  }
  const caseContext = String(body.caseContext || '').slice(0, LIMITS.caseChars);
  if (!caseContext.trim()) throw new RequestError(400, 'caseContext is required');
  if (path === '/v1/coach/round') {
    return { status: 200, body: await coach.roundAdvice({ caseContext, round: body.round }) };
  }
  const result = path === '/v1/coach'
    ? await coach.reply({ mode: body.mode, caseContext, turns })
    : await coach.feedback({ mode: body.mode, caseContext, turns });
  return { status: 200, body: result };
}
