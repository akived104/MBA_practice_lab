# MBA Practice Lab

## Deploy

- **Web app (Netlify):** Add new site > Import an existing project > pick this repo. `netlify.toml` does the rest: it installs Flutter 3.47.8 and runs `flutter build web --no-web-resources-cdn`, publishing `build/web`. If the Flutter build ever fails, `netlify_build.sh` deploys the prebuilt copy in `prebuilt_web/` instead. Optional Netlify environment variables: `COACH_URL`, `COACH_ACCESS_CODE`, `USE_PREBUILT=1`.
- **AI case coach (Render):** New > Blueprint > pick this repo. `render.yaml` deploys `coach_server/`; set `ANTHROPIC_API_KEY` in Render, never in the repo.

A Flutter application where students take managerial roles in fictional
businesses, make decisions, see modeled consequences, and explain what they
learned. It started from the **suggested first release** in the product spec
(`trial app specs.docx`) and now adds accounts, more realistic simulations,
an Insights blog and a progress scorecard.

### Eleven simulations

| Subject | Simulation | What it feels like |
| --- | --- | --- |
| General management & ERP | **Run the Company** | Six months running a snack maker through ERP-style screens: sales orders (SD), production planning and MRP (PP), purchasing and stock (MM), and finance (FI). Every month produces ERP reports (SD-01 … FI-03) and a balance sheet that reconciles. |
| Finance | **Growing Sales, Shrinking Cash** | Working capital, credit terms and a credit facility. |
| Finance | **Fund the Expansion** | Four years of capital budgeting: NPV, debt vs equity, fixed vs floating rates, refinancing, payout policy and the share price. |
| Marketing | **The Price–Volume Dilemma** | Pricing, elasticity and reference prices. |
| Marketing | **Launch on a Limited Budget** | Segment, price and a ₹10 L channel budget; CAC, LTV and a festival sale. |
| Operations | **The Capacity Bottleneck** | Bottlenecks, WIP, Little's law and quality. |
| Supply chain | **Demand Shock** | Six weeks of ordering with lead times, express freight, point-of-sale data sharing and the bullwhip effect. |
| Entrepreneurship | **Survive the Next Six Months** | A start-up's runway: hiring, burn multiple, pricing and raising with dilution. |
| Negotiation | **The Supplier Agreement** | Four sessions, four issues, a BATNA, counter-offers and managing the deal afterwards. |
| Organisational behaviour | **The High-Performing but Difficult Team** | A qualitative people-management case scored on trust, output, wellbeing and fairness. |
| Strategy (integrated) | **Turn Around the EV Maker** | Five quarters as CEO of a fictional Pune e-scooter maker: price, marketing, target segment, production, battery supplier and capital projects together. Q2 a rival price cut, Q3 a battery disruption, Q4 a demand surge with a fleet order, Q5 cash pressure and an expansion choice (alternative conditions reshuffle and resize these events within fixed bounds). The rival reacts to your pricing by rule, and every quarter is scored for decision quality. |

Each simulation has standard and alternative conditions, a stakeholder inbox
with urgent messages, round headlines, an evidence room, a decision journal
with a numeric forecast, a debrief and a transfer question. The simulations
are original teaching cases inspired by the format of business-school
simulations; they do not reproduce any publisher's content.

### Accounts, Insights and Progress

- **Sign up and log in.** Accounts are local-first: they live on the device,
  passwords are salted and hashed (PBKDF2-HMAC-SHA256, 20,000 iterations), and
  every attempt belongs to the signed-in account. Several people can share a
  device. To move to another device, use **Progress → Create backup** and
  **Restore backup**. Syncing across devices needs a backend (see below).
- **Insights** (blog). Twenty posts across ten domains: the tools used in each
  field and crisp interview briefs on current themes, with talking points and
  questions to prepare. Posts are dated "as of early 2026". Each domain also
  shows **live headlines** from Google News (last 7 days, cached for 3
  hours). Browsers block reading news feeds directly, so the web build offers
  a button that opens the latest headlines in Google News; the mobile and
  desktop apps show them in the app.
- **Progress scorecard.** A 0–100 progress index built from breadth (30%),
  reflection (20%), transfer answers (20%), forecast calibration (15%) and
  Insights read (15%), with levels, milestones, subject and concept mastery,
  and faculty rubric averages when reviews are released. **Download
  transcript** produces a PDF with a verification code (a SHA-256 fingerprint
  of the completed attempts). Anyone with the learner's backup file can
  recompute the code under **Progress → Verify a transcript**. The index
  measures practice and reflection, not ability, and is not a grade.

### AI case coach

After every simulation (on the debrief and summary screens) students can:

- **Debrief my decisions.** The coach reads the attempt's full record
  (plan, decisions, results, predictions and reflections) and asks one
  probing question at a time about what drove the results, which
  assumptions failed and which concept explains it, then gives three
  interview-ready takeaways.
- **Mock interview on this case.** The coach plays a case interviewer,
  turns the simulation into a client case, and moves through clarifying
  questions, structure, numbers, a twist and a recommendation. **End and
  get feedback** gives a scorecard (structure, quantitative reasoning,
  business judgement, communication), strengths, improvements and a
  stronger closing answer.

- **Boardroom Challenge.** From the BizSim scope: a board of four (CFO,
  CMO, COO, CEO) questions the decisions in the attempt, each citing the
  student's own rounds and figures. The board's assessment scores decision
  quality on financial (30%), market (20%), operational (20%), strategic
  (20%) and risk (10%) dimensions, gives a 0–100 decision-quality score,
  a note from each board member and what to do differently.

### BizSim features

Built from the BizSim scope document. The rule throughout: the engine
calculates, the AI explains, and the student decides.

- **Decision quality every round.** Engines that support it (the EV
  turnaround) score each round 0–100 on financial performance 30%, market
  20%, operational efficiency 20%, strategic decision-making 20% and risk
  management 10%, shown as a breakdown on the round results.
- **Business advisor.** After each round, **Ask the AI advisor** explains
  where the company stands, what each decision did and its trade-off, what
  the market and competitor did, the concept at work and what to watch
  next. It quotes only figures from the case record and never tells the
  student what to decide. Offline, a rule-based advisor builds the same
  card from the engine's feedback.
- **Market intelligence and scenario generation** in the EV engine are
  deterministic rules (rival price reactions; event order and severity
  drawn from bounded templates with the session seed), so attempts stay
  comparable and replayable.
- **Leaderboard** (Progress → Leaderboard): best finished attempt per
  person, ranked by average decision quality, or by the headline metric
  for other simulations. It covers accounts and the sample class on this
  device; a shared class leaderboard needs a backend.
- **Voice coach.** In the debrief, mock interview and Boardroom
  Challenge, tap the mic to speak an answer (the transcript appears in the
  box to check and edit before sending) and the speaker icon to hear
  questions read aloud, with a different voice pitch for each board
  member. Spoken answers get a **Delivery** card with pace, filler words,
  long pauses and answer-first. Speech recognition runs in the browser or
  on the device (Chrome, Edge, Safari, Android, iOS; not Firefox); audio
  is never stored or sent, only the text.

### Practice coach (AI agent)

The **Coach** tab is an AI agent that works across everything the student
has done, not just one attempt. It reads their progress, concept mastery,
attempts and interview scores through tools, then acts: it proposes a
practice plan (saved as a checklist whose steps open the simulation,
drill, mock interview or Boardroom Challenge), offers the next
simulation, and drills the student on weak concepts, scoring each answer
(drill scores appear on Progress). It shows which data it checked, quotes
only figures the simulation engines calculated, and never acts without a
tap. Offline, a rule-based coach makes a plan from weak concepts and
unfinished simulations and runs simple drills.

The AI coach uses Claude through the small proxy in `coach_server/`, which
keeps the Anthropic API key off students' devices. See
[coach_server/README.md](coach_server/README.md) to deploy it, then build
with `--dart-define=COACH_URL=https://…` or enter the address under
**Settings → AI case coach**. Without a server the app uses an offline
coach (scripted, case-specific questions and automated interview checks).
Conversations are saved per account, included in backups, and mock
interviews count towards a Progress milestone and the transcript.

The original first-release features remain: the full student journey
(choose → readiness check → brief → plan → decide → consequences → reflect →
debrief → transfer question → replay or save), dashboard, decision journal,
structured three-layer feedback, controlled replay and comparison, faculty
assignment and review, and portfolio export.

All work is labelled as simulated. The app does not claim to replace an MBA,
certify competence, or predict workplace performance.

## Running

Requires Flutter 3.38+ (built and tested with Flutter 3.47.8 / Dart 3.13).

```bash
flutter pub get
flutter run                 # any connected device, or -d chrome / -d macos …
flutter test                # engine, store, coach and widget tests
flutter build web --release --no-web-resources-cdn \
  --dart-define=COACH_URL=https://your-coach-server   # optional
(cd coach_server && npm install && npm test)          # coach server tests
```

Platforms generated: Android, iOS, web, macOS, Windows, Linux.

Start by creating an account on the sign-up screen. To explore the faculty
tools quickly: choose **Faculty** during onboarding,
open **Faculty → Administration → Generate demo class**, then look at the
class dashboard and review queue. Demo attempts are labelled everywhere and
can be cleared.

## What maps to the spec

| Spec module | Where |
| --- | --- |
| A. Onboarding & learning profile | `ui/screens/onboarding_screen.dart` — only a name is required; stage, subjects, interests, goals and accessibility are optional. Subject check-ins (`DiagnosticScreen`) suggest a starting point without labelling ability. |
| B. Subject & concept map | `content/catalog.dart`, `ui/screens/discover_screen.dart` (Subject → Topic → Concept → Decision → Scenario), `concept_screen.dart` (explanation, prerequisites, decisions, linked simulations, misconceptions, sources). |
| C. Scenario library | `ScenarioLibrary` — filters for subject, concept, role, industry, difficulty, duration, individual/team, decision style, assigned/self-directed. Information card in `scenario_detail_screen.dart`. |
| D. Simulation workspace | `workspace_screen.dart` — brief, dashboard (charts with table alternatives), decision controls (sliders + numeric inputs, choices, toggles) with inline validation, evidence room, decision journal; autosaved drafts, round deadlines, lock confirmation, recovery. |
| E. Decision journal | Six pre-round prompts incl. numeric prediction and confidence; post-round "which assumption failed / next adjustment". |
| F. Feedback & debrief | `round_result_screen.dart` (outcome, concept and reasoning feedback; stakeholder responses; cash/profit reconciliation), `debrief_screen.dart` (timeline, predictions vs outcomes, concept explanations, reflection questions, memo, transfer question). |
| G. Replay & comparison | Same-conditions replay reuses seed and event schedule; new-conditions replay uses the alternative schedule. `compare_screen.dart` shows decision and outcome differences, changed assumptions, trade-offs and the limits of the comparison. |
| H. Learning portfolio | `portfolio_screen.dart` — select rounds, reasoning, reflection, faculty feedback, "what I would do differently"; private by default; Markdown export labelled SIMULATED. |
| 8. Faculty & admin | `ui/screens/faculty/` — courses, cohorts, enrolment, teams with roles; assignment builder (scenario, conditions, deadline, attempts, required reflections/memo, round timer, feedback release); facilitation (open / pause / close, open rounds one at a time); class dashboard (decision patterns, outcome spread, prediction calibration, common misconceptions, suggested debrief topics); rubric review with release; template-based scenario drafts through a review workflow; product metrics; data export. |
| 9. Assessment | Business outcomes are shown separately from the five-dimension decision-quality rubric (weights 20/25/20/15/20) and the transfer question. Automated feedback never sets a grade. |
| 10. Safeguards | See below. |

## Architecture

```
lib/
  engine/     Pure-Dart rules engines (no Flutter imports) + shared contract
  content/    Concepts, scenario cards, diagnostics, rubric, Insights posts
  data/       Models, persistence, AppStore, local accounts, news, progress

  ui/         Screens and widgets
```

- **Engines** (`engine/*.dart`) are deterministic functions of
  `(state, decisions, round, conditions, seed)`. They use their own seeded
  PRNG so results are identical on every platform, publish their assumptions
  and order of events, and carry a version string.
- **AppStore** (`data/app_store.dart`) is the session and round coordinator.
  Every state transition goes through it.
- **Persistence** is behind `KeyValueStore`. The shipped implementation uses
  `shared_preferences` (local to the device); `MemoryStore` is used in tests.

### Engineering safeguards implemented

- A round can be submitted only once and only in order (`submitRound`).
- Completed rounds are never rewritten; drafts are separate from records.
- Each attempt pins the scenario model version and seed; if the model version
  changes, old attempts keep their results but can't continue, so results stay
  reproducible.
- Interrupted sessions resume at the exact step (`ui/session_router.dart`).
- Tests check impossible states (negative cash, inventory, WIP), balance-sheet
  and cash-ledger reconciliation every month, unit conservation on the
  production line, and reproducibility.
- Calculation failures are caught, logged as product metrics, and leave the
  student's draft intact.
- Account data export and full deletion are in Settings.

### Working-capital model notes

The opening accounts reconcile: cash ₹15 L + receivables ₹18 L + inventory
3,000 × ₹600 = ₹18 L, less payables ₹10 L, gives equity ₹41 L. Each month
follows a fixed order of events (financing → production → sales →
collections → supplier payments → fixed costs → interest → insufficient-cash
rule). If cash would go negative, the unused facility is drawn automatically
(1% fee). Any shortfall beyond that becomes an overdue payable with a 2% late
fee. All parameters are listed in the app and in the engine source.

## Deliberate scope limits (and how to extend)

The spec's own first release defers these, and this build does too:

- **Server-side calculation, cloud accounts and multi-device classes.**
  This build is local-first: accounts and attempts stay on the device, so on a single device faculty review the attempts
  stored there (or the generated demo class). To run a real cohort, add a
  backend (the spec suggests PostgreSQL plus managed auth). Implement
  `KeyValueStore` (or replace `AppStore` persistence) against it, and move
  `engine/` to the server unchanged, since it has no Flutter dependency.
- **AI assistance.** In-simulation feedback stays rule-based, grounded in
  session data, labelled as automated, and students can challenge it. AI is
  used only in the post-simulation case coach, which never sets a grade.
- **Team play and the integrated capstone.** Team allocation and roles exist
  in courses. Team simulation and the capstone are listed on the Roadmap tab.
- **Remaining roadmap subjects** (strategy, HR, analytics, product, project
  management, ethics) appear on the Roadmap tab as "in development" rather
  than as shallow content.
- **Insights posts are curated, not live.** Refresh `content/insights.dart`
  periodically; only the headlines section is live.
- **Notifications and n8n workflows** (reminders, scheduled reports) belong
  with the backend.

All parameters are invented teaching assumptions. Before using the app with
students, a subject expert should review the scenario content and models.
