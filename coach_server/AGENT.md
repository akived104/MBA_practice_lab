# The MBA Practice Lab agent

The practice coach is an AI agent built on Claude. It works across
everything a student has done in the app, decides for itself what to look
at, and takes actions: it plans the student's practice, points them to the
next simulation, and drills and scores them on weak concepts.

Code: [`agent.mjs`](agent.mjs) (tools, system prompt, agent loop),
[`server.mjs`](server.mjs) (`POST /v1/agent`, the Claude call),
app side in `lib/data/practice_coach.dart` and
`lib/ui/screens/practice_coach_screen.dart`.

## How it works

```
Student opens the Coach tab or types a message
        │
        ▼
App builds a learner snapshot (profile, progress, attempts with full
records, concept mastery, drills, interview scores) and sends it with the
conversation to POST /v1/agent
        │
        ▼
Coach server runs the agent loop (up to 8 steps):
   Claude ──asks for tools──► server runs them on the snapshot
     ▲                              │
     └──────tool results────────────┘
        │  when Claude stops asking for tools
        ▼
Reply + actions (plan card, open-simulation button, drill score, practice case)
+ the list of tools it used ("what I checked")
        │
        ▼
App shows them; nothing happens until the student taps
```

## Tools

| Tool | Kind | What it does |
| --- | --- | --- |
| `get_learner_overview` | Read | Profile and progress scorecard (0–100 practice index and its parts) |
| `list_simulations` | Read | The simulations, the concepts each teaches, and the student's attempts on each |
| `list_attempts` | Read | The student's attempts, newest first, with a one-line result |
| `get_attempt_record` | Read | One attempt in full: plan, decisions, engine results, forecasts, reflections |
| `get_concept_mastery` | Read | Status of every concept, flagged weak concepts with evidence, drill scores |
| `get_interview_history` | Read | Mock interview and Boardroom Challenge scores |
| `propose_practice_plan` | Action | A 2–6 step plan card the student can save as a checklist |
| `offer_simulation` | Action | A button that opens one simulation |
| `record_drill_score` | Action | Scores the student's answer to a drill question (1–5), shown on Progress |
| `create_practice_case` | Action | Writes a new case on top of a simulation: a fictional company, market and twist, at standard, harder or hardest difficulty. The engine still calculates every number |

All tools use strict JSON schemas. The server checks every id the agent
uses against the snapshot and returns an error the agent can recover from
if one is wrong.

## Practice cases: new simulations that never run out

When a student finishes a simulation, they can ask the coach for a new
case (or tap **Get a new practice case** on the summary screen). The agent
calls `create_practice_case` and picks:

- a simulation the student has played, ideally one that teaches a weak concept;
- a fictional company, an Indian market and a twist ("your biggest customer
  wants longer credit");
- a difficulty that rises each time: **standard** (standard conditions),
  **harder** (alternative conditions, so events arrive differently) or
  **hardest** (alternative conditions plus a 10-minute limit per round).

The app runs the case on the same tested engine with a fresh random seed,
and swaps the engine's company name for the case's in every brief and
message. The story is new; the maths is the engine's. Offline, the app
picks from a built-in list of 20 case settings instead.

## Guardrails

- **The engine calculates, the AI explains.** The agent may quote only
  figures returned by its tools, which come from the simulation engines.
- **The AI advises, the student decides.** Actions appear as cards; the
  agent cannot start a simulation, change decisions or save anything by
  itself. Only drill scores are recorded, and only for answers the student
  gave.
- **Bounded.** At most 8 tool steps per turn, capped request sizes, a
  fixed system prompt, rate limiting and an optional class access code on
  the server. The API key stays on the server.
- **Safe failure.** Refusals fall back to another model on the server
  (`fallbacks: "default"`); if the server can't be reached, the app offers
  a rule-based offline coach with the same plan and drill features.

## Model

`claude-sonnet-5-5` by default with adaptive thinking at `medium` effort
(`COACH_MODEL` and `COACH_EFFORT` change these). Thinking blocks are passed
back unchanged between steps of the loop, and the system prompt is cached.

## Try it without the app

```
cd coach_server
npm install
npm run demo:mock    # scripted stand-in for Claude, no key needed
npm run demo         # real agent; needs ANTHROPIC_API_KEY
```

The demo loads a sample student from `demo/sample_learner.json` (a
fictional student with two finished simulations), prints the tools the
agent called and the actions it took, and lets you chat with it. The coach opens the session itself; then
type, for example, "Drill me on my weakest concept". `demo/sample_session_mock.txt` shows a
run with the scripted stand-in. The stand-in follows fixed rules to show
the loop; the real agent's replies differ and are chosen by Claude.

## Tests

`npm test` runs the server and agent tests (tool validation, the loop,
id checks, step cap, refusals) against a fake Claude client.
