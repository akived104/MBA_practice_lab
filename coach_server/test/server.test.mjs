import { test } from 'node:test';
import assert from 'node:assert/strict';

import { createCoach, createRateLimiter, createServer, toMessages } from '../server.mjs';

function fakeClient(responses) {
  const calls = [];
  return {
    calls,
    beta: {
      messages: {
        async create(params) {
          calls.push(params);
          return responses.shift();
        },
      },
    },
  };
}

const textResponse = (text, stop = 'end_turn') => ({
  stop_reason: stop,
  content: [{ type: 'thinking', thinking: '' }, { type: 'text', text }],
});

async function withServer(options, fn) {
  const server = createServer({ log: { error() {} }, ...options });
  await new Promise((r) => server.listen(0, r));
  const base = `http://127.0.0.1:${server.address().port}`;
  try {
    await fn(base);
  } finally {
    server.close();
  }
}

const post = (url, body, headers = {}) => fetch(url, {
  method: 'POST',
  headers: { 'content-type': 'application/json', ...headers },
  body: JSON.stringify(body),
});

test('toMessages starts with a user turn and merges same-role turns', () => {
  const m = toMessages([
    { role: 'coach', text: 'Hello' },
    { role: 'student', text: 'A' },
    { role: 'student', text: 'B' },
  ], 'START');
  assert.deepEqual(m, [
    { role: 'user', content: 'START' },
    { role: 'assistant', content: 'Hello' },
    { role: 'user', content: 'A\n\nB' },
  ]);
  assert.deepEqual(toMessages([], 'START'), [{ role: 'user', content: 'START' }]);
});

test('reply sends the fixed prompt, case record and fallback settings', async () => {
  const client = fakeClient([textResponse('Why did cash fall in month 2?')]);
  await withServer({ coach: createCoach({ client }) }, async (base) => {
    const res = await post(`${base}/v1/coach`, {
      mode: 'debrief',
      caseContext: 'Case: Growing Sales',
      turns: [],
    });
    assert.equal(res.status, 200);
    assert.deepEqual(await res.json(), { reply: 'Why did cash fall in month 2?' });
  });
  const p = client.calls[0];
  assert.equal(p.model, 'claude-sonnet-5-5');
  assert.equal(p.fallbacks, 'default');
  assert.deepEqual(p.betas, ['server-side-fallback-2026-07-01']);
  assert.deepEqual(p.thinking, { type: 'adaptive' });
  assert.match(p.system, /debrief the student's decisions/);
  assert.match(p.system, /<case_record>\nCase: Growing Sales/);
  assert.equal(p.messages[0].role, 'user');
});

test('feedback uses structured output and returns parsed JSON', async () => {
  const fb = {
    overall: 3, summary: 'Solid.', scores: [], strengths: ['a'],
    improvements: ['b'], strongerAnswer: 'c',
  };
  const client = fakeClient([textResponse(JSON.stringify(fb))]);
  await withServer({ coach: createCoach({ client }) }, async (base) => {
    const res = await post(`${base}/v1/coach/feedback`, {
      caseContext: 'Case',
      turns: [{ role: 'coach', text: 'Q?' }, { role: 'student', text: 'My answer' }],
    });
    assert.equal(res.status, 200);
    assert.deepEqual((await res.json()).feedback, fb);
  });
  assert.equal(client.calls[0].output_config.format.type, 'json_schema');
  assert.match(client.calls[0].messages[0].content, /Candidate: My answer/);
});

test('refusals and bad requests return clear errors', async () => {
  const client = fakeClient([textResponse('', 'refusal')]);
  await withServer({ coach: createCoach({ client }) }, async (base) => {
    let res = await post(`${base}/v1/coach`, { mode: 'debrief', caseContext: 'C', turns: [] });
    assert.equal(res.status, 422);
    res = await post(`${base}/v1/coach`, { mode: 'poem', caseContext: 'C', turns: [] });
    assert.equal(res.status, 400);
    res = await post(`${base}/v1/coach`, { mode: 'debrief', caseContext: '', turns: [] });
    assert.equal(res.status, 400);
    res = await post(`${base}/v1/coach/feedback`, { caseContext: 'C', turns: [] });
    assert.equal(res.status, 400);
    res = await fetch(`${base}/v1/other`, { method: 'POST' });
    assert.equal(res.status, 404);
  });
});

test('access code, CORS and health', async () => {
  const client = fakeClient([textResponse('Hi')]);
  await withServer({
    coach: createCoach({ client }),
    accessCode: 'class-2026',
    allowedOrigins: ['https://lab.example'],
  }, async (base) => {
    let res = await post(`${base}/v1/coach`, { mode: 'interview', caseContext: 'C', turns: [] });
    assert.equal(res.status, 401);
    res = await post(`${base}/v1/coach`, { mode: 'interview', caseContext: 'C', turns: [] },
      { 'x-coach-access-code': 'class-2026', origin: 'https://lab.example' });
    assert.equal(res.status, 200);
    assert.equal(res.headers.get('access-control-allow-origin'), 'https://lab.example');
    res = await fetch(`${base}/health`, { headers: { origin: 'https://evil.example' } });
    assert.equal(res.headers.get('access-control-allow-origin'), null);
    assert.deepEqual(await res.json(), { ok: true, model: 'claude-sonnet-5-5', accessCode: true, agent: true });
  });
});

test('rate limiter allows max requests per window', () => {
  let t = 0;
  const allow = createRateLimiter({ max: 2, windowMs: 1000, now: () => t });
  assert.equal(allow('a'), true);
  assert.equal(allow('a'), true);
  assert.equal(allow('a'), false);
  assert.equal(allow('b'), true);
  t = 1000;
  assert.equal(allow('a'), true);
});

test('round advice uses the advisor prompt and structured output', async () => {
  const advice = {
    position: 'Profit fell to ₹1.2 Cr.', decisions: [{ decision: 'Price', effect: 'x', tradeOff: 'y' }],
    market: 'Rival cut price.', concept: 'Price elasticity', watchNext: 'Cash buffer',
  };
  const client = fakeClient([textResponse(JSON.stringify(advice))]);
  await withServer({ coach: createCoach({ client }) }, async (base) => {
    const res = await post(`${base}/v1/coach/round`, { caseContext: 'Case record', round: 2 });
    assert.equal(res.status, 200);
    assert.deepEqual((await res.json()).advice, advice);
    const bad = await post(`${base}/v1/coach/round`, { caseContext: 'Case record', round: 0 });
    assert.equal(bad.status, 400);
  });
  const p = client.calls[0];
  assert.equal(p.output_config.format.type, 'json_schema');
  assert.match(JSON.stringify(p.system), /advisor|analyst/i);
  assert.match(p.messages[0].content, /round 2/i);
});
