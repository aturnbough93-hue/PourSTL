# PourSTL web Bartender AI gateway (disabled by default)

The existing account-free web app retains local Bar Assistant functionality.
The Pages Function at `/api/bartender` is a narrowly scoped customer route to the
existing standalone Bar Assistant Worker. This draft does **not** provision a
service binding, create a widget, deploy, enable provider calls, or issue
live customer sessions. The source-only issuer is included but disabled. It must
remain disabled until each release gate below passes.

## Browser contract

- Only the existing canonical production origin `https://pourstl.com` is accepted;
  preview and other origins fail closed. No cross-origin access is offered.
- GET `/api/bartender`, with same-origin credentials and fetch metadata, returns
  `{"enabled":true,"sessionReady":true}` only when the gateway has valid
  activation configuration, a fixed service binding, and a verified short-lived
  session. Otherwise it returns both false, or denies a cross-origin request.
  If no valid cookie exists but the session issuer is configured and an edge
  visitor identity is available, GET supplies exactly
  `{"enabled":false,"sessionReady":false,"challengeReady":true,"sitekey":"…"}`
  with the configured public sitekey only. These are not provider-health or
  billing checks.
- POST `/api/bartender` with `Content-Type: application/json`, exact same-origin
  Origin and the HttpOnly session cookie. Exact four-field JSON:
  `{"question":"…","conversationId":"UUIDv4","requestId":"UUIDv4","requestDay":"YYYY-MM-DD"}`.
  Only the current UTC day is accepted. Preserve request ID and original day if
  repeating an interrupted request; do not generate a replacement automatically.
  The conversation ID is not an actor ID. Question length is capped at 2,000
  characters and the whole incoming body at 8 KiB.
- Success is `200 {"answer":"…"}`. All other results are generic errors:
  400 invalid, 401 session missing/invalid, 403 forbidden, 405 wrong method,
  413 too large, 415 wrong media type, 502 upstream error, 503 unavailable/quota/
  duplicate, or 504 downstream timeout. Never render HTML or repeat automatically
  after an error. Use local mode instead.
- All responses are non-cacheable. No credentials, raw user question, request
  body, session cookie, or trace payload is emitted to analytics.

The gateway makes a new request through the fixed `BAR_ASSISTANT_SERVICE`
service binding to `https://assistant.pourstl.com/v1/assistant/turn`, never a
client-selected URL. The binding must point to the existing Worker
`pourstl-bar-assistant`. It sends only the bounded question and conversation ID
plus the configured bearer, verified opaque actor, and derived UUID/day. All
incoming actor, bearer, or other upstream headers are ignored. Downstream UUID
derivation is domain-separated SHA-256 over the verified actor, day, and client
idempotency key, truncated to UUIDv4 format. Signing-key rotation does not reset
replay protection. Durable Worker quotas are authoritative.

## OmniAgent on the visitor's own bar (disabled)

`/api/bartender-agent` lets OmniAgent do things in PourSTL Web: stock My Bar,
fill the shopping list, open and scale recipes, save or delete the visitor's own
recipes, mark favorites and run the prep timer. It is a separate route because
it receives names from the visitor's bar. It has its own switch
(`BARTENDER_AGENT_ENABLED`) and its own choice in the page ("Let OmniAgent see
and change my bar"), and it needs everything `/api/bartender` needs: the same
session cookie, service binding, bearer and daily limits.

**Who does what.** The model only chooses actions. The page checks each one
against `website/bar-agent-tools.js`, carries it out on the data in the
visitor's browser, and sends the result back for the next step. The gateway and
the Worker run no action, keep no conversation, and have no access to a
visitor's data beyond what a request contains. There are no admin, shell,
repository, network or account tools.

- GET returns `{"agent":true}` only when the switch is on and the gateway is
  fully configured, otherwise `{"agent":false}`. It says nothing about the
  session or the model's health.
- POST takes exactly
  `{"consent":"bar-agent-v1","requestId":"UUIDv4","requestDay":"YYYY-MM-DD","turn":{…}}`,
  up to 33 KiB. `turn` holds the question, up to six earlier messages, a
  description of the bar and the steps taken so far. The Worker checks it in
  full (`workers/bar-assistant/src/agent-turn.ts`) and refuses anything
  malformed with 400.
- Success is `200 {"answer":"…"}` or
  `200 {"calls":[{"name":"…","input":{…}}]}` with one to six calls. Errors are
  the same generic ones as `/api/bartender`.
- A visitor's request takes one model call per step, usually two or three and
  never more than five. Each step has its own request ID and is counted
  separately.

**In the page.** Every change is listed with Undo. Deleting or replacing one of
the visitor's recipes, or removing more than a few items at once, waits for them
to press a button. Measures shown come from the catalog, never from the model.
Questions recognized as being about allergies, diets, medicine or privacy are
answered by local rules and never sent. Names in the bar and in recipes are
treated as information, so text hidden in a recipe name cannot unlock an action
the visitor does not see or could not undo. A failure gives the local answer;
two in a row turn the choice off until the dialog is opened again.

**Model.** `@cf/zai-org/glm-4.7-flash` on Workers AI, chosen because it supports
tool calls and is available on the Workers Free plan. It has been tested here
only with a scripted stand-in; try it for real before launch (step 5 below).

**Suggested first limits.** These are for the owner to approve, not defaults;
nothing runs until all six are set.

| Worker setting | First value |
| --- | --- |
| `BAR_ASSISTANT_GLOBAL_REQUESTS` | `450` |
| `BAR_ASSISTANT_GLOBAL_INPUT_BYTES` | `5400000` |
| `BAR_ASSISTANT_GLOBAL_OUTPUT_TOKENS` | `360000` |
| `BAR_ASSISTANT_ACTOR_REQUESTS` | `60` |
| `BAR_ASSISTANT_ACTOR_INPUT_BYTES` | `720000` |
| `BAR_ASSISTANT_ACTOR_OUTPUT_TOKENS` | `48000` |

That is about 180 visitor requests a day, and about 24 for one network address.
An agent step is estimated at 14–25 neurons, so a usual day stays inside the
10,000 free neurons [Cloudflare gives each account](https://developers.cloudflare.com/workers-ai/platform/pricing/).
On the Workers Free plan nothing is billed: past the free amount calls fail and
visitors get the local answer. On Workers Paid, a day that used up every
reservation would cost under $1. These are estimates from byte counts and list
prices; compare them with the Workers AI dashboard after the first real day.

## Anonymous trusted issuer (source-only, disabled)

The account-free web client must obtain explicit cloud-processing consent and
run the official Turnstile widget with action `bartender_session`. It sends
same-origin POST `/api/bartender-session` with
`{"turnstileToken":"…","consent":"cloud-bartender-v1"}`. The route only permits
the exact canonical host, two fields, an application/json body up to 4 KiB and
one token up to 2,048 printable characters. No actor, URL, token secret or
claims can be provided by the client. The issuer must be explicitly enabled
and configured, and the existing gateway must also be ready. The browser
must recheck capability GET after successful issuance; no automatic challenge
retry. If any step fails, use the local assistant.

The server makes exactly one bounded attempt to the official Siteverify URL
with a 5-second total deadline. It refuses redirects, errors, malformed,
oversized, false, wrong-host, wrong-action or stale responses. It requires
boolean success, hostname `pourstl.com`, action `bartender_session`, and a
challenge timestamp at most five minutes old. Only the secret and submitted
challenge token are sent, not the visitor IP or question. Cloudflare describes
[Turnstile tokens as single use](https://developers.cloudflare.com/turnstile/get-started/server-side-validation/),
subject to network convergence; no provider retry or token idempotency key is
used. Real token reuse must be tested against the registered widget before
activation. The mock verifies strict replay refusal, not production provider
behavior. This draft does not contain a separate durable challenge-token
replay ledger; the same daily actor/global inference caps constrain concurrent
or repeated issuance.

### Anonymous actor identity and privacy

There is no account identity. The issuer requires a valid Cloudflare
`CF-Connecting-IP` edge header and fails closed if absent or malformed. It
normalizes IPv4 (including mapped IPv6) or buckets native IPv6 by /64. It then
computes a daily pseudonymous actor UUID using domain-separated HMAC-SHA256
with a dedicated independent random 32-byte `BAR_ASSISTANT_ACTOR_KEY`. IPv4
NAT/shared networks and IPv6 /64 prefixes may share daily limits; a changed
address may change the bucket. This limits simple cookie-clearing or challenge
refresh from bypassing per-actor quotas, not all distributed abuse. The global
Worker quota is authoritative. An expired session cannot cross the UTC day.

Raw IP is not stored or sent to the AI model or Siteverify by this app. The
signed cookie and Worker quota ledger receive only the daily opaque actor UUID;
the app performs no raw IP logging. The Cloudflare network and verification
widget still process network metadata under their own terms. Verify provider
retention and the actual account-level logging and export settings before
activation; never claim that platform logging is disabled from source alone.
Disclose this anonymous actor mechanism and likely shared limits to users.

[Cloudflare header documentation](https://developers.cloudflare.com/fundamentals/reference/http-headers/)
warns same-zone Worker subrequests can change the client-IP header. Confirm
the canonical route is reached directly via the trusted edge and any same-zone
worker path is trusted; do not accept an arbitrary alternate proxy or
client-supplied X-Forwarded-For. Before live use require an authorized rate-rule
covering issuer traffic, including malformed requests, and verify a blocked
request without invoking Siteverify. Check the existing zone's capabilities
and no-cost allowance instead of assuming it is available.

### Signed session contract

Use a separate, randomly generated 32-byte secret in server-only secure
storage as `BAR_ASSISTANT_SESSION_KEY` (canonical unpadded base64url, 43
characters). Keep the actor key independent, stable within each UTC day, and
rotate it only after disabling inference and at a day boundary to avoid
resetting the daily actor quota. Bearer, session key, actor key and Turnstile
secret must be distinct.

- On successful verification the issuer returns `200 {"sessionReady":true}`
  and sets `__Host-pour_bartender=v1.<payload>.<signature>`.
  `Secure; HttpOnly; SameSite=Strict; Path=/; Max-Age` at most 300 seconds,
  ending no later than the next UTC day. No Domain attribute.
- Payload: unpadded base64url of UTF-8 JSON with exact fields
  `iss: "pourstl-bartender-session-v1"`, `aud: "https://pourstl.com"`,
  `sub: <stable daily opaque UUIDv4>`, `iat` and `exp` as integer Unix
  seconds, `consent: "cloud-bartender-v1"`, `abuse: "verified"`.
- Signature: unpadded canonical base64url HMAC-SHA256 of ASCII
  `v1.<payload>` with the 32 decoded secret bytes. WebCrypto verifies
  signatures. Duplicate cookies are rejected and expiry is checked again
  immediately before inference dispatch.
- No cookie is set on denial or error. Errors are generic: 400 invalid
  request, 401 verification required, 403 forbidden, 405 method, 415 media,
  or 503 service unavailable. Do not automatically retry a used token.
- A visitor cookie is not evidence that the current production issuer is
  enabled; both gateway and issuer default off in the repository.

## Activation checklist

1. Review the source-only issuer design, disclose network-derived daily
   anonymous actor and shared limits, validate real direct trusted edge and
   configure approved WAF rate protection. Register the approved widget on
   `pourstl.com` with action `bartender_session`; place only public sitekey in
   `BARTENDER_TURNSTILE_SITEKEY`, its separate secret in secure server storage
   `BARTENDER_TURNSTILE_SECRET`, and independent actor HMAC key in
   `BAR_ASSISTANT_ACTOR_KEY`. Test actual challenge, replay, and refusals.
2. Confirm the existing Cloudflare project and add the narrowly scoped service
   binding to the named existing Worker. Store a separate high-entropy
   `BAR_ASSISTANT_GATEWAY_TOKEN` (32–512 printable non-space ASCII characters)
   matching the Worker bearer and the independent session-signing key. Verify
   neither is publicly exposed. No secrets in repository or static assets.
3. Review actual provider data-handling, retention, account telemetry/export
   and confirmed quota/cost. Apply the Worker privacy/quota gates; don't enable
   real inference from a synthetic test or an estimated price.
4. Only after approval set `BARTENDER_GATEWAY_ENABLED=true` and
   `BARTENDER_SESSION_ENABLED=true` for the verified
   canonical deployment, never indiscriminately for preview and production.
   Verify one real authorized test, unauthenticated refusal, replay, quota,
   failure fallback, disclosure and removal of the capability upon disable.
   Roll back by setting gateway, issuer and Worker enable switches false.
   Issuer disable alone stops new cookies; gateway disable immediately stops
   existing sessions from calling inference.
5. To offer OmniAgent on the bar, deploy the Worker first (an older one has no
   `/v1/assistant/agent` route), then set `BARTENDER_AGENT_ENABLED=true` with the
   two switches above. On the live page, ask it to add bottles, open a drink for
   four, list what is missing for a drink, save and delete a recipe, and undo;
   ask about an allergy and check that no request leaves the browser. Setting
   the switch false removes the choice at once and leaves general questions
   working.
6. When it is on, update the home and support pages, which still describe the
   web assistant as offline, and the sentence in `website/privacy.html` that says
   the online choices are off.
7. Actual Cloudflare configuration and signed customer-session issuance are not
   verified by this source-only change.

## Offline tests

From `workers/bar-assistant`, use the existing pinned dependencies and run
`npm run typecheck && npm run format:check && npm test`. The suite compiles the
actual Pages functions with Wrangler and calls the actual bundled Worker and
SQLite Durable Object using Miniflare and synthetic signed sessions. A local outbound service stub intercepts the fixed Siteverify URL and tests
actual cookie issuance, token replay and abuse identities. The model binding
is also a local stub, not a real provider. Nothing in the test needs an
account, widget, live URL, provider credential, or deployment.
