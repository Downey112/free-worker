# free-worker

A read-only MCP worker for Claude Code. Claude hands it drafting, file reading, web lookups and reviews; it sends each task to the first model that still has quota, and moves to the next when one runs out. The first choice is ILMU's GLM 5.3; direct Claude Code, Antigravity/Gemini, Codex and other providers remain available as fallbacks or explicit preferences.

## Providers, in fallback order

| Name | What | Needs | Web search |
| --- | --- | --- | --- |
| `ilmu` | ILMU API (YTL AI Labs, the model behind ILMUcode) · `ilmu-glm-5.3`. **Paid** pay-as-you-go credit; first choice for drafting, file reading, reviews and web lookups | `setup ilmu` | yes (server-side search, RM0.04/search) |
| `claude` | Claude Code CLI · Sonnet, locked to restricted no-tool mode | `claude` installed and logged in | no |
| `agy-high` | Antigravity CLI · Gemini 4 Hydrogen (High) | agy installed and logged in | yes |
| `agy-xhigh` | Antigravity CLI · Gemini 4 Hydrogen (XHigh) | same | yes |
| `agy-medium` | Antigravity CLI · Gemini 4 Hydrogen (Medium) | same | yes |
| `agy-low` | Antigravity CLI · Gemini 4 Hydrogen (Low) | same | yes |
| `copilot` | GitHub Copilot CLI (Auto model) | `copilot` installed and logged in | yes (web_fetch, web lookups only) |
| `gemini` | Gemini API free key | `setup gemini` | Google Search grounding |
| `mistral` | Mistral API free credits | `setup mistral` | no |
| `groq` | Groq free API (gpt-oss-120b) | `setup groq` | browser search |
| `codex` | OpenAI Codex CLI on the ChatGPT plan, locked to read-only/no-tools mode | `codex` installed and logged in | no |
| `openrouter` | OpenRouter `:free` models (50/day) | `setup openrouter` | no |
| `ilmu-flash` | ILMU API · `ilmu-glm-5.3-flash` (~10x cheaper than GLM 5.3), last-resort backup | same key | yes (server-side search, RM0.04/search) |

Providers without a key are skipped. When a provider returns a quota error (agy's "Resets in …", HTTP 429, or HTTP 402 / ILMU `billing.*` for no credit left), it cools down for that long and the next one is used. Each answer ends with the provider used, a session id, and which providers it fell back past.

Reviews (`review`) try ILMU GLM 5.3, direct Claude Sonnet, then Antigravity/Gemini. Web lookups go ILMU GLM 5.3 → Copilot (web_fetch only) → Gemini → Groq → ILMU Flash, with Antigravity/Gemini last.

## Tools

- `delegate(prompt, files?, cwd?, prefer?)`: drafting and analysis.
- `analyze_files(files, question, prefer?)`: read text, code, CSV, Markdown and PDF files and answer with file + line/page citations.
- `web_lookup(query, prefer?)`: current facts with source URLs.
- `browse(urls, question, prefer?)`: open 1–5 pages in headless Chromium (JavaScript rendered, e.g. GitHub repo pages or docs sites), read their visible text, and answer with the page URL cited for every claim. One-time setup: `uv run --with playwright==1.63.0 playwright install chromium`.
- `review(content? | files?, focus?, prefer?)`: an adversarial second opinion.
- `follow_up(session_id, question, prefer?)`: revision rounds; any provider can continue a session.
- `status()`: which providers are set up, cooling down, and used today.

`prefer` puts named providers first, e.g. `["claude"]`, `["codex"]`, `["ilmu"]` or `["agy-xhigh"]`.

## Safety

- Every prompt starts with the READ-ONLY line, and the server itself never writes outside `~/.free-worker`.
- It refuses to read `~/.claude` (except `CLAUDE.md`, the SOUL role files `agents/*.md`, and the briefed skills `skills/full-stack-ai-agent-stack/SKILL.md` and `skills/build-ui/` `SKILL.md` + `references/*.md`), `.env*`, keys, `.ssh`, `.aws`, gcloud config, credential stores, browser profiles, `~/.threads-mcp`, and its own key file.
- API keys live in `~/.free-worker/config.json`, entered through a hidden prompt, and are scrubbed from any error text.
- Sessions (which can contain file text) are deleted after 7 days.
- `browse` only reads: it loads pages and never clicks, types or fills forms. Each page gets a fresh browser context in a separate child process (killed with its Chromium if it hangs), never your real Chrome profile or its logins. Only public http/https hosts are allowed; every request a page makes is checked, redirects are followed one hop at a time with each hop checked, so nothing reaches localhost or your LAN (tested with a page that tried an image, fetch, WebSocket, meta refresh and a 302 into `127.0.0.1`). Service workers are blocked, WebSockets are mocked and never connect, downloads are off, and page text is passed to the model as untrusted data.
- agy gets file paths rather than file text, and tasks longer than ~24,000 characters skip agy (Windows command-line limit).
- `claude` runs Claude Code in restricted mode with no built-in tools, no MCP servers, no Chrome and no session persistence. It only receives text that free-worker has already checked and inlined.
- Copilot runs in an empty folder with its built-in MCP servers off. Drafting, analysis and review tasks give it no tools at all, so it only sees the text free-worker passes it, after the blocklist above. Only web lookups give it a tool: `web_fetch` and nothing else (no shell, write or other file tools), with any URL allowed, and those calls send only the query text, never files. Copilot CLI has no read-only switch and ignores `--available-tools=""`, which is why the no-tool allowlist holds a tool name that doesn't exist. Copilot's own saved copy of each session is deleted right after the call. Prompts go to GitHub, so files passed to this provider leave the machine, as they do with the other API providers.
- `codex` (OpenAI Codex CLI on the ChatGPT plan, after `copilot` in delegate/analyze/review) runs in an empty folder with `--ephemeral --sandbox read-only` and 22 features switched off (`CODEX_FEATURES_OFF`: shell, code-execution host, image viewer, sub-agents, web, ChatGPT apps/plugins, browser, computer use…). Read-only alone is not enough on Windows: Codex could still view images anywhere and call ChatGPT app connectors (deploy sites, change sharing). Tested 2026-11-27 on codex-cli 0.172.0: a canary file could not be read directly, through the tool host or through a sub-agent. Sign in once with `codex login`.
- `vertex-neon` / `vertex-carbon` / `vertex-argon` (Gemini Enterprise, Gemini 4 Neon / Carbon / Argon) use a Gemini Enterprise seat on a government-run account, so they are **never for personal data**. They and agy (the personal Google AI plan) back each other up: when agy is out of quota the task goes to `vertex-neon`, and a task that names a vertex provider in `prefer` falls back to agy and to nothing else (its follow-ups too). Tasks marked `personal=true`, or containing an email address, Malaysian mobile number or MyKad number, skip vertex; that check is only a safety net, so set the flag. No web lookups on vertex. Sign in with `scripts/vertex-login.ps1` (its own gcloud folder, `~/.rakyatdigital-gcloud`, owner-only), and again whenever the sign-in expires. Project and app ids go in `~/.free-worker/config.json` as `"vertex": {"project", "app_id"}`. Every call appears in that account's Gemini history. Prompts are capped at 30,000 characters.

## Add a free key (optional, any time)

Run in your own PowerShell window. Never paste keys into the chat.

```
uv run --script C:/Users/courts/free-worker/server.py setup groq
uv run --script C:/Users/courts/free-worker/server.py setup gemini
uv run --script C:/Users/courts/free-worker/server.py setup mistral
uv run --script C:/Users/courts/free-worker/server.py setup openrouter
uv run --script C:/Users/courts/free-worker/server.py setup ilmu   # one key enables ilmu-flash and ilmu
```

The script checks the key against the provider's model list and picks a model automatically (or uses the model you name after the provider).

ILMU is not free: it spends the pay-as-you-go balance in the ILMU Console (shared with the ILMUcode desktop app). Per 1M tokens: `ilmu-glm-5.3` RM5.15 in / RM16.05 out, `ilmu-glm-5.3-flash` RM0.55 in / RM1.85 out (docs.ilmu.ai, checked 18 Nov 2026). GLM 5.3 is tried first on every drafting, file-reading and review task, so it uses credit on each call; Flash is the last backup. When the balance runs out (HTTP 402) both cool down for a day and the free providers take over. ILMU answers are streamed, because ILMU cuts off non-streaming requests after about 110 seconds. The ILMUcode desktop app signs in through the browser and has no key; make an API key in the console instead.

Get keys at: console.groq.com/keys · aistudio.google.com/apikey · console.mistral.ai/api-keys · openrouter.ai/settings/keys · console.ilmu.ai/dashboard/keys

Check everything: `uv run --script C:/Users/courts/free-worker/server.py status`

## Registered in Claude Code

```
claude mcp add free-worker --scope user -- uv run --script C:\Users\courts\free-worker\server.py
```
Restart Claude Code to load the tools.
