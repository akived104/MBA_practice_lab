# MBA Practice Lab coach server

The AI case coach in the app talks to this small server. The server holds
your Anthropic API key and calls Claude, so students never need a key and
the key never ships inside the app.

The server only does case coaching. Its prompts are fixed, request sizes
are capped, each IP address is rate-limited, and you can require a class
access code.

| Endpoint | What it does |
| --- | --- |
| `POST /v1/coach` | Debrief or mock-interview reply. Body: `{mode, caseContext, turns}` |
| `POST /v1/coach/feedback` | Scores a finished mock interview (structured JSON) |
| `GET /health` | Status check used by **Settings → AI case coach → Test connection** |

## 1. Get an API key

Create a key at [console.anthropic.com](https://console.anthropic.com)
under **API keys**, and add credit to the account. As a rough guide, a
full debrief or a mock interview with feedback costs about 10 to 30 US
cents with the default model (`claude-opus-5-5`). Setting `COACH_EFFORT=low`
or a smaller model such as `claude-sonnet-5-5` lowers that. Set a monthly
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
| `COACH_MODEL` | `claude-opus-5-5` | Claude model |
| `COACH_EFFORT` | `medium` | Reasoning effort (`low` is faster and cheaper) |
| `PORT` | 8787 | Port to listen on |

The server opts into Anthropic's server-side fallback, so if a request is
declined by a safety classifier, the API retries it on a recommended
fallback model.

## Privacy

Each request carries the student's case record (their simulated decisions,
results and written reflections) and the coach conversation. The server
does not store anything. Anthropic processes the requests under your API
account's terms. Tell students this before they use the coach (the app
also shows a notice).

## Tests

```bash
npm install
npm test
```

The tests use a fake Claude client, so they need no key or network.
