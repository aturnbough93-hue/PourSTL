# PourSTL Bar Assistant Worker

The Worker routes general cocktail and bartending questions through the isolated
OmniAgent inference policy and a server-selected Workers AI adapter. The
checked-in deployment configuration defaults OFF; this candidate is not a
deployed or customer-facing integration.
The Bar Assistant in both the iPhone app and PourSTL Web uses local rules by
default. The iPhone app does not call the Worker. PourSTL Web reaches it only
through the [Pages gateway](../../docs/BARTENDER_GATEWAY.md), after the visitor
opts in, and the Worker cannot read either app's stored data.

| Route                      | What it does                                                                    |
| -------------------------- | ------------------------------------------------------------------------------- |
| `POST /v1/assistant/turn`  | Answers one general question: a single model turn with no history and no tools. |
| `POST /v1/assistant/agent` | Chooses the next step for OmniAgent on the visitor's own bar.                   |

## General questions

Send a `POST /v1/assistant/turn` with `Content-Type: application/json` and an
`Authorization: Bearer <token>` header. Keep the token in a trusted server or
operator environment. The trusted gateway must supply `X-Pour-Actor-ID` (opaque
server-issued UUIDv4), `X-Pour-Request-ID` (unique UUIDv4 retained across retries),
and `X-Pour-Request-Day` (UTC date, YYYY-MM-DD). Never trust client-supplied actor
or request headers; gateway identity, rate/abuse checks, and consent are
separate required gates. Use a random UUIDv4 as `conversationId`. The ID is
validated for compatibility but is not propagated into tracing or model context.
The question can be up to 2,000 characters. The JSON body can be up to 8 KiB.

```json
{
  "conversationId": "538ab8a5-221d-40b5-98cd-179da28f4839",
  "question": "How do I scale a Negroni for six servings?"
}
```

The response is JSON with an `answer` string. The conversation ID is validated only.
Answer generation uses the current question.

## OmniAgent on the visitor's bar

`POST /v1/assistant/agent` takes the same headers. The body, up to 32 KiB, holds
the question, up to six earlier messages, a description of the visitor's bar and
the tool results so far; `src/agent-turn.ts` checks every field. The response is
either `{"answer":"…"}` or `{"calls":[{"name":"…","input":{…}}]}`.

`src/agent.ts` makes one model call with the tool list from
`website/bar-agent-tools.js`, the same file the page uses to check and run them.
No tool has code here: the browser carries out each call and comes back with the
results. After four rounds the model must answer. Output is limited to 800
tokens and a call to 15 seconds, nothing is retried, and nothing is logged.

Both routes share one switch and one set of daily limits. Suggested first values
are in the [gateway document](../../docs/BARTENDER_GATEWAY.md).

## OmniAgent policy and durable admission

`src/bartender-inference.mjs` is vendored byte-for-byte from
[OmniAgent commit 659608a2](https://github.com/aturnbough93-hue/omniagent/blob/659608a23111dbe52b967dae63c873757aee0fc3/src/bartender-inference.mjs),
Git blob `64007f9748141d2d3c299110f9e72fa45007c334`. No runtime GitHub dependency.
The declared TS interface describes the local adapter contract; the original
policy file must not be reformatted. On the general-question route the fixed
Workers AI model receives only the policy system prompt, bounded question/output limit and abort signal;
there are no tools, admin capabilities or automatic fallback/provider retries.

`BartenderQuota` uses a private SQLite Durable Object namespace, one instance
per UTC day. It transactionally reserves one request, system+question UTF-8
bytes and the full maximum output-token budget against both actor and global
counters. Duplicate request IDs across actors are denied for that day; denied
or timed-out attempts are never refunded. A retry must preserve the original
request ID and day; stale day headers are rejected. The gateway must never
reissue old retries under a new request identity. Ledger stores opaque UUID
keys, counts and no prompts/answers; cleanup alarm deletes each day's records
after the following UTC day. Actual provider-side cost is **not** inferred
from these conservative admission units.

Activation requires all seven explicit settings: `BAR_ASSISTANT_ENABLED`
exactly `true`, and positive decimal limits in
`BAR_ASSISTANT_GLOBAL_REQUESTS`, `BAR_ASSISTANT_GLOBAL_INPUT_BYTES`,
`BAR_ASSISTANT_GLOBAL_OUTPUT_TOKENS`, `BAR_ASSISTANT_ACTOR_REQUESTS`,
`BAR_ASSISTANT_ACTOR_INPUT_BYTES`, `BAR_ASSISTANT_ACTOR_OUTPUT_TOKENS`.
Actor limits cannot exceed global; caps must be selected only after actual
provider quota/cost, retention and authorization review. Missing, invalid,
zero or out-of-range configuration, missing bindings, ledger errors, duplicate
admissions, and timeouts fail closed. `enable_abortsignal_rpc` is explicit
because the pinned Workers runtime otherwise rejects the policy's cancellation
signal at the AI service boundary.

The new Durable Object binding/migration would create production resources if
deployed: **do not deploy or enable without the separate deployment and
provider-usage approvals**. No public gateway or client wiring is included.

## Local validation

Run from this directory with Node.js 22.18 or later.

```sh
npm ci
npm run format:check
npm run typecheck
npm test
```

`npm test` builds with Wrangler in dry-run mode and exercises the bundled Worker
against a stubbed Workers AI binding. It requires no Cloudflare account or
credentials.

## Privacy defaults

AI SDK telemetry is explicitly disabled, including recording inputs and outputs.
The Worker does not wrap model calls in Agents observability or pass the
conversation ID to telemetry. Wrangler disables Worker observability, logs and
traces by default. Provider warnings are suppressed, and provider errors return
a generic response and are not logged by this application.

The question still goes to the configured Workers AI provider for inference.
These settings do not establish provider-side retention, account-level
logging/export policy, deletion of existing traces, or current deployment
settings. Verify those independently before accepting confidential or customer
data. Do not enable payload recording or send real personal data during QA.

## Production deployment

The Worker is deployed as `pourstl-bar-assistant` in the Cloudflare account that
owns the pourstl.com zone, at
`https://assistant.pourstl.com/v1/assistant/turn`. That hostname is a Workers
custom domain. The `workers.dev` route and Preview URLs are off. The checked-in
configuration disables traces and Workers Logs; verify the currently deployed
settings separately.

`BAR_ASSISTANT_TOKEN` is set as a Worker secret and is not stored in this
repository. To rotate it, set a new value with
`npx wrangler secret put BAR_ASSISTANT_TOKEN` from this directory and update the
callers. To redeploy, run `npx wrangler deploy` while signed in to that account.
