# MBA Practice Lab coach server

The AI case coach in the app talks to this small server. The server holds
your Anthropic API key and calls Claude, so students never need a key and
the key never ships inside the app.

The server only does case coaching. Its prompts are fixed, request sizes
are capped, each IP address is rate-limited, and you can require a class
access code.

| Endpoint | What it does |
| --- | --- |
| `POST /v1/coach` | Debrief, mock-interview or Boardroom Challenge reply. Body: `{mode, caseContext, turns}` with mode `debrief`, `interview` or `boardroom` |
| `POST /v1/coach/feedback` | Scores a finished mock interview or Boardroom Challenge (structured JSON). Body: `{mode, caseContext, turns}` |
| `POST /v1/coach/round` | The business advisor's reading of one round (structured JSON). Body: `{caseContext, round}` → `{advice}` |
| `POST /v1/agent` | The practice coach agent (below). Body: `{learner, turns}` → `{reply, actions, looked}` |
| `GET /health` | Status check used by **Settings → AI case coach → Test connection** |

## The practice coach agent

Full write-up, architecture and a terminal demo: [AGENT.md](AGENT.md).

`agent.mjs` turns the coach into an agent. The app sends a snapshot of the
student's data (progress scorecard, concept mastery, the list of
simulations, their attempts with full records, drill and interview
scores). Claude then runs a tool loop on this server and decides for
itself what to read and what to do:

| Tool | Kind | What it does |
| --- | --- | --- |
| `get_learner_overview` | read | Profile, progress index and its components |
| `list_simulations` | read | Catalogue with ids, subjects, concepts, attempts |
| `list_attempts` | read | The student's attempts with a one-line result |
| `get_attempt_record` | read | One attempt's full record (rounds, decisions, results, predictions, reflections) |
| `get_concept_mastery` | read | Concept status, weak concepts with evidence, drill scores |
| `get_interview_history` | read | Mock interview and Boardroom Challenge scores |
| `propose_practice_plan` | action | Shows a 2–6 step plan card the student can save |
| `offer_simulation` | action | Shows a button that opens one simulation |
| `record_drill_score` | action | Scores the student's answer to a drill question (1–5) |
| `create_practice_case` | action | Writes a new case (fictional company, market, twist, difficulty) on top of a simulation |

Guardrails, from the BizSim scope document: the simulation engines
calculate and the agent explains, so it may quote only figures that come
from tool results; actions are cards the student accepts or ignores, and
the agent never makes simulation decisions for the student; the server
checks every id an action uses and returns an error to Claude if it is
wrong. Tools use strict schemas, the loop stops after 8 steps, and each
reply lists the tools used so the app can show "Checked your progress,
concept mastery…".

## Business advisor

`/v1/coach/round` combines BizSim's business analyst, decision evaluator
and market intelligence roles in one call. It returns `position`,
`decisions` (decision, effect, trade-off), `market`, `concept` and
`watchNext`. The prompt allows only figures that appear in the case record
and forbids telling the student what to do next.

## Boardroom Challenge

Mode `boardroom` puts the student in front of a board (CFO Priya Menon,
CMO Arjun Rao, COO Kavita Shah, CEO Vikram Desai) who question the
decisions in the case record. The assessment scores decision quality, not
just profit, on the BizSim weights: financial performance 30%, market
20%, operational efficiency 20%, strategic decision-making 20%, risk
management 10%. The app turns these into a 0–100 decision-quality score.

## 1. Get an API key

Create a key at [console.anthropic.com](https://console.anthropic.com)
under **API keys**, and add credit to the account. As a rough guide, a
full debrief or a mock interview with feedback costs a few US cents
with the default model (`claude-sonnet-5-5`). Setting `COACH_EFFORT=low`
lowers that; `COACH_MODEL=claude-opus-5-5` gives deeper coaching at about
twice the price. Set a monthly
spend limit in the Anthropic Console.

## 2. Deploy

The server needs Node.js 20 or later. Pick one option.

**Render (simplest).** Put the project in a GitHub repository. In Render,
choose **New → Blueprint**, select the repository, and Render reads
`coach_server/render.yaml`. Enter `ANTHROPIC_API_KEY` (and optionally
`COACH_ACCESS_CODE`) when asked. Render gives you an address such as
`https://mba-practice-lab-coach.onrender.com`.

**Any Docker host** (Fly.io, Railway, Google Cloud Run, Azure Container
Apps, a VM):

```bash
cd coach_server
docker build -t mpl-coach .
docker run -p 8787:8787 -e ANTHROPIC_API_KEY=sk-ant-... mpl-coach
```

**Plain Node** (for trying it on your laptop):

```bash
cd coach_server
npm install
ANTHROPIC_API_KEY=sk-ant-... npm start     # http://localhost:8787
```

Open `<address>/health` in a browser. You should see `{"ok":true,...}`.

## 3. Point the app at it

Either:

- build the app with the address baked in, so every student uses it:

  ```bash
  flutter build web --release --no-web-resources-cdn \
    --dart-define=COACH_URL=https://your-coach-address \
    --dart-define=COACH_ACCESS_CODE=optional-code
  ```

- or, in the running app, open **Settings → AI case coach**, enter the
  address (and access code), and choose **Test connection** and **Save**.

Until a server is set, and whenever it cannot be reached, the app offers an
offline coach with scripted, case-specific questions and automated
interview checks.

## Settings

See `.env.example`. All are environment variables.

| Variable | Default | Purpose |
| --- | --- | --- |
| `ANTHROPIC_API_KEY` | required | Your Anthropic API key |
| `COACH_ACCESS_CODE` | none | If set, the app must send this code |
| `ALLOWED_ORIGINS` | `*` | Comma-separated web origins allowed to call the server. Set it to your web app's address in production |
| `RATE_LIMIT_PER_10_MIN` | 40 | Requests per IP address per 10 minutes |
| `COACH_MODEL` | `claude-sonnet-5-5` | Claude model (`claude-opus-5-5` for deeper, slower, costlier coaching) |
| `COACH_EFFORT` | `medium` | Reasoning effort (`low` is faster and cheaper) |
| `PORT` | 8787 | Port to listen on |

The server opts into Anthropic's server-side fallback, so if a request is
declined by a safety classifier, the API retries it on a recommended
fallback model.

## Privacy

Each request carries the student's case record (their simulated decisions,
results and written reflections) and the coach conversation. Practice
coach requests also carry the student's progress data and up to 12 recent
attempt records. The server
does not store anything. Anthropic processes the requests under your API
account's terms. Tell students this before they use the coach (the app
also shows a notice).

## Tests

```bash
npm install
npm test
```

The tests use a fake Claude client, so they need no key or network.
