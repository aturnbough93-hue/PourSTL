# PourSTL Bar Assistant Worker

The Worker answers general cocktail and bartending questions through Workers AI.
The Bar Assistant in both the iPhone app and PourSTL Web uses local rules.
Neither app calls the Worker, and it has no access to either app's stored data.
Each accepted API question starts a single model turn without conversation history.

## API

Send a `POST /v1/assistant/turn` with `Content-Type: application/json` and an
`Authorization: Bearer <token>` header. Keep the token in a trusted server or
operator environment. Use a random UUIDv4 as `conversationId`. The ID is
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
a generic response and are not logged
by this application.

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
