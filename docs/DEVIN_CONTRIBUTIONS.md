# Devin Contributions Wiki

> Scoped to Devin's contributions only, based on commit authorship (`devin-ai-integration[bot]`, `devin/*` branches, and `Co-Authored-By: Devin AI` trailers). Source: Andrew's exported Devin transcript, Dec 21, 2026.

**Background:** Asked to export its memory and session chats, Devin said it could not: it has no access to a persistent memory store or a history of past sessions, each conversation starts fresh, and it can only see the current conversation plus whatever repositories are indexed for search. It pointed to the Devin web app's session history (no bulk export), copying the current conversation, or reconstructing answers by searching `omniagent` or PourSTL. Andrew then asked for a wiki detailing what each repo does, limited to the parts Devin has done.

---

## Repo: `aturnbough93-hue/omniagent`

Devin's code footprint in this repo is a single PR: **#2** `devin/1795973098-loopback-only-dashboard`, merged **2026-12-07**. Everything else (control plane, orchestration engine, autopilot, dashboard UI) was built by the owner and Codex. However, Devin is also a first-class execution target inside the app — OmniAgent is a local multi-agent orchestrator that can delegate tasks to Devin sessions.

### Loopback-only dashboard hardening (Devin's code)

The dashboard server previously bound to `0.0.0.0` on macOS/Linux and only enforced loopback checks on Windows. Devin's change made the unauthenticated API local-only on every platform:

- `LISTEN_HOST` changed from platform-conditional to always `'127.0.0.1'` in `src/server.js` (`server.js:12-15`).
- The `isLoopbackRequest` Host/Origin check now applies to all requests, not just Windows — rejecting foreign Host headers (DNS rebinding) and cross-origin API writes with `403` (`server.js:1258-1265`).
- Added `test/server-access.test.js` (73 lines): spawns the server on an OS-assigned port and asserts external interfaces refuse connections, local origins succeed, foreign Host headers get `403`, and cross-origin POSTs are blocked (`server-access.test.js:1-10`).
- Added `npm test` script using default `node --test` discovery (Windows-compatible, no shell glob) (`package.json:6-13`).
- README updated to document the loopback-only behavior.
- Devin Review also self-fixed 3 findings in the PR (Windows test discovery, port collisions, stdout chunk-boundary matching) and deliberately left remote/proxy access out of scope, noting it would expose an unauthenticated remote-command-execution surface.

### Devin as a provider — sessions, tasks, and functions

OmniAgent treats Devin as a delegating agent rather than a synchronous text model. The relevant machinery (all in `src/server.js` unless noted):

- **Provider registration:** `devin` is registered in the providers catalog with `kind: 'devin'`, endpoint `https://api.devin.ai`, billed via ACUs (`server.js:112-117`).
- **`runDevin(conn, prompt)`:** the core function that starts a Devin session — `POST /v1/sessions` with the prompt, a title (`OmniAgent delegation <timestamp>`), tag `omniagent`, and an optional `max_acu_limit` from the connection config. Returns the session URL as `externalUrl` (`server.js:720-740`).
- **`testConnection`:** validates the Devin API key via `GET /v1/sessions?limit=1` without creating a session (`server.js:932-938`).
- **`executeConnection`:** dispatches `kind === 'devin'` connections to `runDevin` (`server.js:815-826`).

#### Tasks that run through Devin sessions

- **Orchestration runs (`executeRun` / `startOrchestration`):** any run can include a Devin connection. Modes:
  - `parallel` — fan-out to all agents
  - `pipeline` — each agent's output feeds the next
  - `consensus` — a judge agent synthesizes answers

  Devin results capture the session URL; PR URLs are scraped from output (`server.js:834-922`).
- **Repository autopilot missions (`startAutopilotMission`):** Devin is one of three "execution-capable" kinds (`cli`, `devin`, `webhook`) eligible for autonomous fix missions. Autopilot scans GitHub repos for issues/workflow failures, clones the repo into a local workspace, and fires a fix run per repo with a cooldown window (`server.js:415-444`).
- **Connection UI:** the dashboard exposes a Devin-specific "max ACU limit" field and marks Devin as a Direct API transport (`app.js:362-385`, `index.html:196`).

> **Note:** these are remote Devin API sessions (`api.devin.ai/v1/sessions`) created from the local app — OmniAgent itself runs locally on `127.0.0.1:4173`, but the Devin work executes in Devin's cloud, not in a local Devin session. There is no Devin CLI/local-session integration in the codebase.

---

## Repo: `aturnbough93-hue/PourSTL`

Devin has a much larger footprint here — roughly a dozen merged PRs spanning the iOS app's Pro/StoreKit layer, TestFlight tooling, web analytics, and docs, plus two early `devin/*` branches reconciled in November. The three runtimes themselves (SwiftUI app, static site, Cloudflare Worker) predate Devin's work.

### Early Devin branches (pre-PR history)

- `devin/1793359749-pour-app` — original app implementation, later superseded; useful fixes retained during the Nov 12 branch reconciliation.
- `devin/1793360139-pour-website` — original website work, already in main history (`BRANCH_RECONCILIATION.md:39-42`).

### Pro entitlements and StoreKit 2 (largest area)

- **Billing grace period (PRs #85, #86, #89):** `ProEntitlementStore` now holds Pro access while a period-end re-check is in flight, bounded so stalled entitlement reads can't lock or unlock Pro forever. Uses a monotonic clock for StoreKit test deadlines instead of wall-clock, keeps the hold through transaction updates, and re-reads entitlements before waking observers. Typed `SKTestSession` billing APIs replaced untyped calls, and grace-period simulation is covered by tests that fail if the simulation is unreachable. Docs in `BETA_CHECKLIST.md` cover sandbox grace testing conditional on the App Store Connect setting.
- **Free vs Pro feature gating (PR #73):** the free/Pro feature upgrade split — Pro costing, 200-serving batches, CSV prep sheets gated by `ProEntitlementStore` and products `bar.pourstl.app.pro.monthly` / `.yearly`.
- **Pro service-operations features (PR #75, branch `devin/pro-service-operations`):** service-industry tooling — batch measures, stock matching, reorder calculations, menu pricing explanations (e.g., zero-ingredient-cost warnings), par-level stock edits starting at zero packages, restock-on-save.

### Event shopping and inventory fixes (PR #78)

- Grouped event shopping by ingredient with canonical product labels for merged aliases.
- Event shopping quantities included in CSV export, kept on one product label.
- Reject invalid par package counts; fix par count clearing.

### TestFlight / release tooling (PRs #77, #79, #83)

- Internal TestFlight distribution prep: `xcodebuild` archive action ordering, App Store Connect key handling docs worded to avoid tripping secrets scans.
- Archive signing preflight fixes and export assertions scoped to the export command.
- Xcode 26 selection and hosted-iOS-SDK verification before checking Apple secrets.

### Web feature analytics (PR #81)

- Privacy-preserving feature analytics for the `/try` browser app: counts visible opens and meaningful feature changes, omits request referrers, stays offline-safe and credential-free, with streamed/cumulative body-size limits and separation of automated traffic.

### Coordination logs (not Devin code)

The daily "coordination log" commits (e.g., `87a18da5`, `821664a9`) are authored by the owner's automation, not Devin — they repeatedly note that an unpaid Devin invoice is blocking Mac QA for the iOS app. PR #92 is referenced as open in those logs.

### Devin's assigned task (currently paused)

Per `COORDINATION.md`, Devin's standing assignment is Mac simulator QA on the current revision — running `scripts/test_ios.sh` and `scripts/qa_simulator_pass.sh` — but it is paused until payment clears and the owner reinstates it. CodeRabbit currently holds the review assignment (`COORDINATION.md:18-30`, `COORDINATION.md:40-47`).

---

## Caveats

- Attribution is based on commit author/trailers and `devin/*` branch names. Commits authored by `aturnbough93-hue` on Devin branches (e.g., merge commits, some TestFlight fixes) may include Devin session work that was committed under the owner's account — Devin said it can't distinguish those from the git metadata alone.
- No Devin "skills" definition files exist in either repo — the only skill match is a CodeRabbit StoreKit pre-merge check doc.
- Devin could not message Grok directly; it said the practical route was writing the wiki into the repo. Per `COORDINATION.md`, Grok's assignment is to log from `pourstl.com`, `COORDINATION.md`, Linear AND-20/AND-31, and Notion.

## Requested placement (from the transcript)

In repo `aturnbough93-hue/PourSTL`, create `docs/DEVIN_CONTRIBUTIONS.md` containing this wiki of Devin's contributions to both repos, then add a one-line pointer in `COORDINATION.md`, under the Grok assignment bullet:

> Also log docs/DEVIN_CONTRIBUTIONS.md for the Devin contributions summary.
