import { test } from 'node:test';
import assert from 'node:assert/strict';

import { AGENT_TOOLS, parseSnapshot, runAgentTool } from '../agent.mjs';
import { createCoach, createServer } from '../server.mjs';

const learner = {
  profile: { name: 'Asha', goal: 'Consulting interviews' },
  progress: { index: 42 },
  simulations: [
    { id: 'working_capital', title: 'Growing Sales, Shrinking Cash', subject: 'finance' },
    { id: 'pricing', title: 'Pricing', subject: 'marketing' },
  ],
  attempts: [{ id: 's1', scenarioId: 'working_capital', status: 'completed', record: 'Month 1: cash ₹4.1 L' }],
  concepts: [{ id: 'ccc', name: 'Cash conversion cycle', status: 'needsWork' }],
  weakConcepts: [{ id: 'ccc', evidence: ['Transfer question'] }],
};

function fakeClient(responses) {
  const calls = [];
  return {
    calls,
    beta: { messages: { async create(p) { calls.push(structuredClone(p)); return responses.shift(); } } },
  };
}

const toolUse = (id, name, input) => ({ type: 'tool_use', id, name, input });

test('every agent tool is strict with a closed schema', () => {
  for (const t of AGENT_TOOLS) {
    assert.equal(t.strict, true, t.name);
    assert.equal(t.input_schema.additionalProperties, false, t.name);
  }
});

test('read tools return snapshot data and hide records from the attempt list', () => {
  const s = parseSnapshot(learner);
  const actions = [];
  assert.equal(runAgentTool(s, 'list_attempts', {}, actions)[0].record, undefined);
  assert.match(runAgentTool(s, 'get_attempt_record', { attempt_id: 's1' }, actions), /₹4.1 L/);
  assert.equal(runAgentTool(s, 'get_attempt_record', { attempt_id: 'x' }, actions).isError, true);
  assert.equal(runAgentTool(s, 'list_simulations', { subject: 'marketing' }, actions).length, 1);
  assert.equal(actions.length, 0);
});

test('action tools validate ids before showing anything', () => {
  const s = parseSnapshot(learner);
  const actions = [];
  const bad = runAgentTool(s, 'propose_practice_plan', {
    title: 'T', summary: '', steps: [{ kind: 'simulation', scenario_id: 'nope', attempt_id: null, concept_id: null, why: '' }],
  }, actions);
  assert.equal(bad.isError, true);
  assert.equal(actions.length, 0);
  runAgentTool(s, 'propose_practice_plan', {
    title: 'T', summary: 'S', steps: [
      { kind: 'drill', scenario_id: null, attempt_id: null, concept_id: 'ccc', why: 'weak' },
      { kind: 'boardroom', scenario_id: null, attempt_id: 's1', concept_id: null, why: 'defend' },
    ],
  }, actions);
  runAgentTool(s, 'record_drill_score', { concept_id: 'ccc', question: 'Q', score: 4, feedback: 'F' }, actions);
  assert.deepEqual(actions.map((a) => a.type), ['plan', 'drill_score']);
  assert.equal(actions[0].steps[1].attemptId, 's1');
});

test('create_practice_case validates the simulation, difficulty and concept', () => {
  const s = parseSnapshot(learner);
  const actions = [];
  const base = {
    scenario_id: 'working_capital', title: 'Kesar Home: cash squeeze', company: 'Kesar Home Essentials',
    market: 'Modern trade in Gujarat', setting: 'Orders have doubled.', twist: 'Longer credit terms.',
    difficulty: 'harder', concept_id: 'ccc', reason: 'You finished the original.',
  };
  assert.equal(runAgentTool(s, 'create_practice_case', { ...base, scenario_id: 'nope' }, actions).isError, true);
  assert.equal(runAgentTool(s, 'create_practice_case', { ...base, difficulty: 'extreme' }, actions).isError, true);
  assert.equal(runAgentTool(s, 'create_practice_case', { ...base, concept_id: 'zzz' }, actions).isError, true);
  assert.equal(runAgentTool(s, 'create_practice_case', { ...base, company: ' ' }, actions).isError, true);
  assert.equal(actions.length, 0);
  runAgentTool(s, 'create_practice_case', { ...base, concept_id: '', setting: 'x'.repeat(900) }, actions);
  assert.equal(actions.length, 1);
  assert.equal(actions[0].type, 'practice_case');
  assert.equal(actions[0].conceptId, null);
  assert.equal(actions[0].setting.length, 700);
  assert.equal(runAgentTool(s, 'create_practice_case', base, actions).isError, true, 'one case per reply');
});

test('agent loop runs tools, returns results in one message and collects actions', async () => {
  const client = fakeClient([
    { stop_reason: 'tool_use', content: [
      { type: 'thinking', thinking: '', signature: 'sig' },
      toolUse('t1', 'get_learner_overview', {}),
      toolUse('t2', 'get_concept_mastery', {}),
    ] },
    { stop_reason: 'tool_use', content: [
      toolUse('t3', 'offer_simulation', { scenario_id: 'pricing', reason: 'New subject' }),
    ] },
    { stop_reason: 'end_turn', content: [{ type: 'text', text: 'Try Pricing next.' }] },
  ]);
  const server = createServer({ coach: createCoach({ client }), log: { error() {} } });
  await new Promise((r) => server.listen(0, r));
  try {
    const res = await fetch(`http://127.0.0.1:${server.address().port}/v1/agent`, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ learner, turns: [] }),
    });
    const body = await res.json();
    assert.equal(res.status, 200);
    assert.equal(body.reply, 'Try Pricing next.');
    assert.deepEqual(body.actions, [{ type: 'open_simulation', scenarioId: 'pricing', reason: 'New subject' }]);
    assert.deepEqual(body.looked, ['get_learner_overview', 'get_concept_mastery', 'offer_simulation']);

    assert.equal(client.calls.length, 3);
    const first = client.calls[0];
    assert.equal(first.model, 'claude-sonnet-5-5');
    assert.deepEqual(first.thinking, { type: 'adaptive' });
    assert.equal(first.fallbacks, 'default');
    assert.equal(first.tools.length, AGENT_TOOLS.length);
    const second = client.calls[1].messages;
    // The assistant turn goes back unchanged, thinking block included,
    // followed by both tool results in one user message.
    assert.equal(second[1].content[0].type, 'thinking');
    assert.equal(second[2].role, 'user');
    assert.deepEqual(second[2].content.map((b) => b.tool_use_id), ['t1', 't2']);
  } finally {
    server.close();
  }
});

test('agent rejects a missing learner snapshot', async () => {
  const server = createServer({ coach: createCoach({ client: fakeClient([]) }), log: { error() {} } });
  await new Promise((r) => server.listen(0, r));
  try {
    const res = await fetch(`http://127.0.0.1:${server.address().port}/v1/agent`, {
      method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ turns: [] }),
    });
    assert.equal(res.status, 400);
  } finally {
    server.close();
  }
});

test('boardroom reply and assessment use the board prompts and schema', async () => {
  const assessment = {
    summary: 'S', scores: [{ dimension: 'Risk management', score: 3, comment: 'C' }],
    boardNotes: [{ member: 'CFO', note: 'N' }], strengths: [], improvements: [], nextMove: 'M',
  };
  const client = fakeClient([
    { stop_reason: 'end_turn', content: [{ type: 'text', text: 'CFO Priya Menon: Why?' }] },
    { stop_reason: 'end_turn', content: [{ type: 'text', text: JSON.stringify(assessment) }] },
  ]);
  const coach = createCoach({ client });
  const r = await coach.reply({ mode: 'boardroom', caseContext: 'CASE', turns: [] });
  assert.match(r.reply, /^CFO/);
  assert.match(client.calls[0].system, /Boardroom Challenge/);
  const f = await coach.feedback({
    mode: 'boardroom', caseContext: 'CASE', turns: [{ role: 'student', text: 'Because cash.' }],
  });
  assert.deepEqual(f.feedback, assessment);
  assert.match(client.calls[1].output_config.format.schema.properties.scores.items.properties.dimension.enum.join(), /Risk management/);
});
