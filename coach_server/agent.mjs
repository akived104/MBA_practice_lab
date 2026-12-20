// The practice coach agent.
//
// Unlike the case coach (one conversation about one attempt), the practice
// coach works across everything the student has done. It decides what to
// look at with read-only tools over a snapshot the app sends, and it can
// take three actions: propose a practice plan, offer a simulation to open,
// and record the score of a drill question it asked.
//
// Guardrails, from the BizSim scope document:
// - The simulation engines calculate; the agent explains. Every figure the
//   agent quotes comes from a tool result, never from its own invention.
// - The agent does not act on the student's behalf. Its actions are shown
//   to the student as cards they can accept or ignore; nothing starts or
//   changes in the app without a tap.
// - Feedback refers to the student's actual decisions and numbers.

import { RequestError } from './errors.mjs';

export const AGENT_LIMITS = {
  iterations: 8,
  snapshotChars: 300_000,
  recordChars: 30_000,
  planSteps: 6,
  caseText: { title: 80, company: 60, market: 80, setting: 700, twist: 300, reason: 300 },
};

export const CASE_DIFFICULTIES = ['standard', 'harder', 'hardest'];

// anyOf rather than a type list: it is in the documented strict subset.
const nullableString = (description) => ({
  anyOf: [{ type: 'string' }, { type: 'null' }],
  description,
});

/** Tool definitions sent to Claude. Kept in a fixed order for caching. */
export const AGENT_TOOLS = [
  {
    name: 'get_learner_overview',
    description:
      "The student's profile (goal, experience, subjects of interest) and their progress scorecard: the 0-100 progress index and its components, simulations completed, forecast calibration, transfer-question accuracy, debriefs and mock interviews. Call this first in a new conversation.",
    strict: true,
    input_schema: { type: 'object', properties: {}, required: [], additionalProperties: false },
  },
  {
    name: 'list_simulations',
    description:
      'The simulations available in the app, with id, subject, topic, difficulty, duration, the concepts each teaches, and how many times the student has attempted and completed it. Use the ids from here when you propose a plan or offer a simulation.',
    strict: true,
    input_schema: {
      type: 'object',
      properties: {
        subject: nullableString('Only simulations in this subject id, or null for all'),
      },
      required: ['subject'],
      additionalProperties: false,
    },
  },
  {
    name: 'list_attempts',
    description:
      "The student's simulation attempts, newest first: attempt id, simulation, status, date, rounds played and a one-line result. Use get_attempt_record for the detail of one attempt.",
    strict: true,
    input_schema: { type: 'object', properties: {}, required: [], additionalProperties: false },
  },
  {
    name: 'get_attempt_record',
    description:
      "The full record of one attempt: the brief, the student's plan, every round's situation, decisions, calculated results, predictions, outcome notes and reflections. The numbers in it come from the simulation engine and are the only figures you may quote about the attempt.",
    strict: true,
    input_schema: {
      type: 'object',
      properties: { attempt_id: { type: 'string', description: 'An id from list_attempts' } },
      required: ['attempt_id'],
      additionalProperties: false,
    },
  },
  {
    name: 'get_concept_mastery',
    description:
      'How each concept stands for the student (not started, practised, needs work, secure), the concepts the app flags as weak with the evidence behind each flag, and the scores of earlier drill questions.',
    strict: true,
    input_schema: { type: 'object', properties: {}, required: [], additionalProperties: false },
  },
  {
    name: 'get_interview_history',
    description:
      'Scores from earlier mock case interviews and Boardroom Challenges, by dimension, with dates.',
    strict: true,
    input_schema: { type: 'object', properties: {}, required: [], additionalProperties: false },
  },
  {
    name: 'propose_practice_plan',
    description:
      "Show the student a practice plan as a card they can save. Each step is a simulation, a drill on one concept, a mock interview or a Boardroom Challenge on a finished attempt. Base every step on evidence from the other tools, and give the reason in the student's terms. The student decides whether to save it.",
    strict: true,
    input_schema: {
      type: 'object',
      properties: {
        title: { type: 'string', description: 'Short title, e.g. "Two weeks on pricing and cash"' },
        summary: { type: 'string', description: 'One or two sentences on why this plan' },
        steps: {
          type: 'array',
          description: 'Two to six steps, in order',
          items: {
            type: 'object',
            properties: {
              kind: { type: 'string', enum: ['simulation', 'drill', 'mock_interview', 'boardroom'] },
              scenario_id: nullableString('Simulation id for simulation steps, else null'),
              attempt_id: nullableString('Finished attempt id for mock_interview and boardroom steps, else null'),
              concept_id: nullableString('Concept id for drill steps (optional for others), else null'),
              why: { type: 'string', description: 'One sentence, citing the evidence' },
            },
            required: ['kind', 'scenario_id', 'attempt_id', 'concept_id', 'why'],
            additionalProperties: false,
          },
        },
      },
      required: ['title', 'summary', 'steps'],
      additionalProperties: false,
    },
  },
  {
    name: 'offer_simulation',
    description:
      'Show a button that opens one simulation so the student can start it. Use it when you recommend a single next simulation. It does not start anything by itself.',
    strict: true,
    input_schema: {
      type: 'object',
      properties: {
        scenario_id: { type: 'string' },
        reason: { type: 'string', description: 'One sentence on why this one next' },
      },
      required: ['scenario_id', 'reason'],
      additionalProperties: false,
    },
  },
  {
    name: 'record_drill_score',
    description:
      "After you asked a drill question in an earlier reply and the student has answered it, record your score so it shows on their Progress page. Score 1 (wrong or missing the idea) to 5 (correct, quantified and well explained). Only score an answer the student actually gave.",
    strict: true,
    input_schema: {
      type: 'object',
      properties: {
        concept_id: { type: 'string' },
        question: { type: 'string', description: 'The drill question, as you asked it' },
        score: { type: 'integer', enum: [1, 2, 3, 4, 5] },
        feedback: { type: 'string', description: 'One or two sentences the student will see' },
      },
      required: ['concept_id', 'question', 'score', 'feedback'],
      additionalProperties: false,
    },
  },
  {
    name: 'create_practice_case',
    description:
      "Write a new practice case on top of one of the simulations, so the student gets fresh practice after finishing it. The case gives the simulation a new fictional company, market and situation; the simulation's engine still calculates every number, with a fresh random draw. Difficulty: 'standard' (standard conditions), 'harder' (alternative conditions: events arrive differently) or 'hardest' (alternative conditions plus a 10-minute limit per round). The case is shown as a card the student can start or ignore.",
    strict: true,
    input_schema: {
      type: 'object',
      properties: {
        scenario_id: { type: 'string', description: 'The simulation the case runs on, from list_simulations' },
        title: { type: 'string', description: 'Short case title, at most 80 characters' },
        company: { type: 'string', description: 'A fictional company name. Never a real company.' },
        market: { type: 'string', description: 'Market, region or segment, for example "Tier-2 cities in Gujarat"' },
        setting: {
          type: 'string',
          description:
            "Two to four sentences setting the scene. Keep the same kind of business and decisions as the simulation (its product, the decisions it asks for), and change the company, market and stakes.",
        },
        twist: { type: 'string', description: 'One sentence on what makes this case different from the original' },
        difficulty: { type: 'string', enum: CASE_DIFFICULTIES },
        concept_id: { type: 'string', description: 'The concept the case practises, from get_concept_mastery, or an empty string' },
        reason: { type: 'string', description: 'One sentence on why this case suits the student now' },
      },
      required: ['scenario_id', 'title', 'company', 'market', 'setting', 'twist', 'difficulty', 'concept_id', 'reason'],
      additionalProperties: false,
    },
  },
];

export const AGENT_SYSTEM = `You are the practice coach inside MBA Practice Lab, a learning app where MBA and PGDM students run fictional business simulations, reflect on them and practise case interviews. You work with one student across everything they have done in the app, and your job is to help them get better at managerial decisions: find what they are weak at, plan their practice, drill them on concepts and point them to the right next simulation.

You have tools that read the student's data in the app, and four actions: propose_practice_plan, offer_simulation, record_drill_score and create_practice_case. Look before you advise: in a new conversation, read the overview and the concept mastery before you recommend anything, and open an attempt's record before you comment on how it went. Read only what you need; don't call every tool every turn.

Ground rules:
- The simulation engine calculates and you explain. Quote figures only from tool results, name the simulation and round they came from, and never invent a number about the student's attempts. If the data doesn't show something, say so.
- You advise; the student decides. Your actions appear as cards the student can accept or ignore. Don't make simulation decisions for them, and don't tell them which inputs to enter in a live round.
- Everything in the app is simulated teaching material. The progress index measures practice and reflection, not ability. Never present a grade, and treat drill scores as practice feedback.
- Use ids exactly as the tools return them.

How to coach:
- Be warm, direct and specific. Write plain prose in short paragraphs, with no headings or tables. Keep replies under 150 words unless the student asks for more.
- When you find a weakness, name the evidence ("in Growing Sales, Shrinking Cash, month 3, you predicted ₹4.1 L of cash and ended at ₹1.2 L") and the concept behind it in a sentence.
- To drill a concept, ask one question at a time that needs reasoning with numbers, ideally using figures from the student's own attempts. When they answer, respond to what they said, give the better answer briefly, and call record_drill_score.
- When you propose a plan, keep it to two to six steps, and favour simulations they haven't done in subjects where they are weak. Then say in one line what to do first.
- When the student has finished a simulation, has tried them all, or asks for a new case or more practice, write one with create_practice_case. Base it on a simulation they have finished, ideally one that teaches a weak concept. Raise the difficulty each time they finish a case on the same simulation (the overview lists their practice cases). Invent a fictional company and a believable Indian market, keep the simulation's kind of business, and never quote numbers the engine hasn't produced. Write one case per turn, and describe it in a sentence rather than repeating the card.
- Use Indian number formats and the ₹ sign when the data does (for example ₹12.5 L).
- End with one clear question or next step.`;

export const AGENT_START_MARKER =
  '(The student has opened the practice coach. Look at their data and greet them with one specific observation and a suggested next step.)';

function clip(s, n) {
  const t = String(s ?? '');
  return t.length <= n ? t : `${t.slice(0, n)}\n[record shortened]`;
}

/** Validates the learner snapshot sent by the app. */
export function parseSnapshot(raw) {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) {
    throw new RequestError(400, 'learner must be an object');
  }
  if (JSON.stringify(raw).length > AGENT_LIMITS.snapshotChars) {
    throw new RequestError(413, 'The learner data is too large.');
  }
  const list = (v) => (Array.isArray(v) ? v : []);
  return {
    profile: raw.profile && typeof raw.profile === 'object' ? raw.profile : {},
    progress: raw.progress && typeof raw.progress === 'object' ? raw.progress : {},
    simulations: list(raw.simulations),
    attempts: list(raw.attempts),
    concepts: list(raw.concepts),
    weakConcepts: list(raw.weakConcepts),
    drills: list(raw.drills),
    interviews: list(raw.interviews),
    plan: raw.plan ?? null,
    cases: list(raw.cases),
  };
}

function toolError(message) {
  return { error: message, isError: true };
}

/**
 * Runs one tool against the snapshot. Read tools return data; action tools
 * validate their input and push an action for the app to show.
 */
export function runAgentTool(snapshot, name, input, actions) {
  const sims = snapshot.simulations;
  const simIds = new Set(sims.map((s) => s.id));
  const attemptIds = new Set(snapshot.attempts.map((a) => a.id));
  const conceptIds = new Set(snapshot.concepts.map((c) => c.id));
  input = input && typeof input === 'object' ? input : {};

  switch (name) {
    case 'get_learner_overview':
      return {
        profile: snapshot.profile,
        progress: snapshot.progress,
        attempts: snapshot.attempts.length,
        currentPlan: snapshot.plan,
        practiceCases: snapshot.cases,
      };
    case 'list_simulations':
      return input.subject
        ? sims.filter((s) => s.subject === input.subject)
        : sims;
    case 'list_attempts':
      return snapshot.attempts.map(({ record, ...rest }) => rest);
    case 'get_attempt_record': {
      const a = snapshot.attempts.find((x) => x.id === input.attempt_id);
      if (!a) return toolError(`No attempt with id ${input.attempt_id}. Use list_attempts.`);
      return clip(a.record || 'No record available for this attempt.', AGENT_LIMITS.recordChars);
    }
    case 'get_concept_mastery':
      return {
        concepts: snapshot.concepts,
        weakConcepts: snapshot.weakConcepts,
        drillScores: snapshot.drills,
      };
    case 'get_interview_history':
      return snapshot.interviews;

    case 'propose_practice_plan': {
      const steps = Array.isArray(input.steps) ? input.steps : [];
      if (steps.length === 0) return toolError('A plan needs at least one step.');
      if (steps.length > AGENT_LIMITS.planSteps) {
        return toolError(`A plan can have at most ${AGENT_LIMITS.planSteps} steps.`);
      }
      for (const [i, s] of steps.entries()) {
        const n = i + 1;
        if (s.kind === 'simulation' && !simIds.has(s.scenario_id)) {
          return toolError(`Step ${n}: unknown scenario_id ${s.scenario_id}. Use list_simulations.`);
        }
        if ((s.kind === 'mock_interview' || s.kind === 'boardroom') && !attemptIds.has(s.attempt_id)) {
          return toolError(`Step ${n}: ${s.kind} needs a finished attempt_id from list_attempts.`);
        }
        if (s.kind === 'drill' && !conceptIds.has(s.concept_id)) {
          return toolError(`Step ${n}: unknown concept_id ${s.concept_id}. Use get_concept_mastery.`);
        }
      }
      actions.push({
        type: 'plan',
        title: String(input.title || 'Practice plan'),
        summary: String(input.summary || ''),
        steps: steps.map((s) => ({
          kind: s.kind,
          scenarioId: s.scenario_id ?? null,
          attemptId: s.attempt_id ?? null,
          conceptId: s.concept_id ?? null,
          why: String(s.why || ''),
        })),
      });
      return 'The plan is shown to the student as a card they can save. Do not repeat every step in your reply.';
    }
    case 'offer_simulation': {
      if (!simIds.has(input.scenario_id)) {
        return toolError(`Unknown scenario_id ${input.scenario_id}. Use list_simulations.`);
      }
      actions.push({ type: 'open_simulation', scenarioId: input.scenario_id, reason: String(input.reason || '') });
      return 'A button to open this simulation is shown to the student.';
    }
    case 'create_practice_case': {
      if (!simIds.has(input.scenario_id)) {
        return toolError(`Unknown scenario_id ${input.scenario_id}. Use list_simulations.`);
      }
      if (!CASE_DIFFICULTIES.includes(input.difficulty)) {
        return toolError(`difficulty must be one of ${CASE_DIFFICULTIES.join(', ')}.`);
      }
      const concept = String(input.concept_id || '');
      if (concept && !conceptIds.has(concept)) {
        return toolError(`Unknown concept_id ${concept}. Use get_concept_mastery, or pass an empty string.`);
      }
      const L = AGENT_LIMITS.caseText;
      const text = (k) => String(input[k] || '').trim().slice(0, L[k]);
      for (const k of ['title', 'company', 'setting']) {
        if (!text(k)) return toolError(`A practice case needs a ${k}.`);
      }
      if (actions.some((a) => a.type === 'practice_case')) {
        return toolError('Write one practice case per reply.');
      }
      actions.push({
        type: 'practice_case',
        scenarioId: input.scenario_id,
        title: text('title'),
        company: text('company'),
        market: text('market'),
        setting: text('setting'),
        twist: text('twist'),
        difficulty: input.difficulty,
        conceptId: concept || null,
        reason: text('reason'),
      });
      return 'The case is shown to the student as a card with a Start button. Introduce it in a sentence; do not repeat the card.';
    }
    case 'record_drill_score': {
      if (!conceptIds.has(input.concept_id)) {
        return toolError(`Unknown concept_id ${input.concept_id}. Use get_concept_mastery.`);
      }
      const score = Number(input.score);
      if (!Number.isInteger(score) || score < 1 || score > 5) {
        return toolError('score must be an integer from 1 to 5.');
      }
      actions.push({
        type: 'drill_score',
        conceptId: input.concept_id,
        question: String(input.question || ''),
        score,
        feedback: String(input.feedback || ''),
      });
      return 'Recorded. The student sees the score and your feedback.';
    }
    default:
      return toolError(`Unknown tool ${name}`);
  }
}

/**
 * Runs the agent loop for one student turn: calls Claude, runs the tools it
 * asks for, and repeats until it answers. `call` is the coach's request
 * function (model, effort, fallbacks and error handling live there).
 */
export async function runAgent({ call, snapshot, messages, log = console }) {
  const actions = [];
  const looked = [];
  const convo = [...messages];
  for (let i = 0; i < AGENT_LIMITS.iterations; i++) {
    const response = await call({
      system: AGENT_SYSTEM,
      messages: convo,
      tools: AGENT_TOOLS,
      maxTokens: 16000,
    });
    // Keep the whole assistant turn, thinking blocks included, so the next
    // request in this loop continues from it unchanged.
    convo.push({ role: 'assistant', content: response.content });

    if (response.stop_reason !== 'tool_use') {
      const reply = response.content
        .filter((b) => b.type === 'text')
        .map((b) => b.text)
        .join('')
        .trim();
      if (!reply && actions.length === 0) {
        throw new RequestError(502, 'The coach returned an empty reply.');
      }
      return { reply, actions, looked };
    }

    const results = [];
    for (const block of response.content) {
      if (block.type !== 'tool_use') continue;
      looked.push(block.name);
      let out;
      try {
        out = runAgentTool(snapshot, block.name, block.input, actions);
      } catch (e) {
        log.error('agent tool failed', block.name, e);
        out = toolError('The tool failed.');
      }
      const isError = Boolean(out && out.isError);
      results.push({
        type: 'tool_result',
        tool_use_id: block.id,
        content: typeof out === 'string' ? out : JSON.stringify(isError ? { error: out.error } : out),
        ...(isError ? { is_error: true } : {}),
      });
    }
    // All results for one assistant turn go back in a single user message.
    convo.push({ role: 'user', content: results });
  }
  throw new RequestError(502, 'The coach took too many steps. Try asking a narrower question.');
}
