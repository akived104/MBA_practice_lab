import { test } from 'node:test';
import assert from 'node:assert/strict';

import { createCoach } from '../core.mjs';
import { createHandler, fetchClient } from '../../netlify/edge-functions/coach.js';

const textResponse = (text) => ({
  stop_reason: 'end_turn',
  content: [{ type: 'text', text }],
});

function fakeClient(responses) {
  return { beta: { messages: { async create() {
    const r = responses.shift();
    if (r instanceof Error) throw r;
    return r;
  } } } };
}

const req = (path, body, headers = {}) => new Request(`https://site.test/api/coach${path}`, body === undefined
  ? { method: 'GET', headers }
  : { method: 'POST', headers: { 'content-type': 'application/json', ...headers }, body: JSON.stringify(body) });

const quiet = { error() {} };

test('health says when the key is missing', async () => {
  const h = createHandler({ apiKey: '', coach: null, log: quiet });
  const res = await h(req('/health'));
  assert.equal(res.status, 200);
  const j = await res.json();
  assert.equal(j.ok, false);
  assert.match(j.error, /AI key/);
});

test('health is ok with a coach', async () => {
  const h = createHandler({ coach: createCoach({ client: fakeClient([]) }), log: quiet });
  const j = await (await h(req('/health'))).json();
  assert.equal(j.ok, true);
  assert.equal(j.model, 'claude-sonnet-5-5');
});

test('a coach reply streams heartbeats and then valid JSON', async () => {
  const slow = { beta: { messages: { async create() {
    await new Promise((r) => setTimeout(r, 60));
    return textResponse('Why did cash fall?');
  } } } };
  const h = createHandler({ coach: createCoach({ client: slow }), heartbeatMs: 10, log: quiet });
  const res = await h(req('/v1/coach', {
    mode: 'debrief', caseContext: 'Case record', turns: [],
  }));
  assert.equal(res.status, 200);
  const text = await res.text();
  assert.match(text, /^ +\{/);
  assert.equal(JSON.parse(text).reply, 'Why did cash fall?');
});

test('errors after the stream starts go in the body with their status', async () => {
  const h = createHandler({ coach: createCoach({ client: fakeClient([]) }), log: quiet });
  const res = await h(req('/v1/coach', { mode: 'nope', caseContext: 'x', turns: [] }));
  const j = JSON.parse(await res.text());
  assert.equal(j.status, 400);
  assert.match(j.error, /mode/);

  const busy = Object.assign(new Error('overloaded'), { status: 429 });
  const h2 = createHandler({ coach: createCoach({ client: fakeClient([busy]) }), log: quiet });
  const j2 = JSON.parse(await (await h2(req('/v1/coach', {
    mode: 'debrief', caseContext: 'x', turns: [],
  }))).text());
  assert.equal(j2.status, 429);
});

test('no key, wrong access code and unknown paths are refused up front', async () => {
  const none = createHandler({ apiKey: '', coach: null, log: quiet });
  assert.equal((await none(req('/v1/coach', {}))).status, 503);
  const coded = createHandler({
    coach: createCoach({ client: fakeClient([]) }), accessCode: 'abc', log: quiet,
  });
  assert.equal((await coded(req('/v1/coach', {}))).status, 401);
  assert.equal((await coded(req('/v1/nothing', {}))).status, 404);
});

test('fetchClient sends the key, version and betas, and retries when busy', async () => {
  const seen = [];
  let n = 0;
  const fake = async (url, init) => {
    seen.push(init);
    n += 1;
    if (n === 1) return new Response(JSON.stringify({ error: { message: 'busy' } }), { status: 529 });
    return new Response(JSON.stringify(textResponse('hi')), { status: 200 });
  };
  const client = fetchClient('sk-test', fake);
  const r = await client.beta.messages.create({ betas: ['b1'], model: 'm', max_tokens: 5 });
  assert.equal(r.content[0].text, 'hi');
  assert.equal(seen.length, 2);
  assert.equal(seen[0].headers['x-api-key'], 'sk-test');
  assert.equal(seen[0].headers['anthropic-beta'], 'b1');
  assert.equal(JSON.parse(seen[0].body).betas, undefined);

  const bad = fetchClient('k', async () => new Response('{"error":{"message":"no"}}', { status: 401 }));
  await assert.rejects(bad.beta.messages.create({}), (e) => e.status === 401);
});

test('through a gateway base URL, betas and fallbacks are left out', async () => {
  const seen = [];
  const fake = async (url, init) => {
    seen.push({ url, init });
    return new Response(JSON.stringify(textResponse('hi')), { status: 200 });
  };
  const client = fetchClient('gw-key', fake, 'https://gateway.example/anthropic/');
  assert.equal(client.gateway, true);
  await client.beta.messages.create({
    betas: ['server-side-fallback-2026-07-01'], fallbacks: 'default', model: 'm',
  });
  assert.equal(seen[0].url, 'https://gateway.example/anthropic/v1/messages');
  assert.equal(seen[0].init.headers['anthropic-beta'], undefined);
  assert.equal(JSON.parse(seen[0].init.body).fallbacks, undefined);

  const direct = fetchClient('k', fake);
  await direct.beta.messages.create({ betas: ['b'], fallbacks: 'default', model: 'm' });
  assert.equal(seen[1].url, 'https://api.anthropic.com/v1/messages');
  assert.equal(JSON.parse(seen[1].init.body).fallbacks, 'default');
});
