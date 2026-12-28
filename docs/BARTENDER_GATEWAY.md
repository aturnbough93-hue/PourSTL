# PourSTL web Bartender AI gateway (disabled by default)

The existing account-free web app retains local Bar Assistant functionality.
The Pages Function at `/api/bartender` is a narrowly scoped customer route to the
existing standalone Bar Assistant Worker. This draft does **not** provision a
service binding, create a widget, deploy, enable provider calls, or issue
customer sessions. It must remain disabled until each release gate below passes.

## Browser contract

- Only the existing canonical production origin `https://pourstl.com` is accepted;
  preview and other origins fail closed. No cross-origin access is offered.
- GET `/api/bartender`, with same-origin credentials and fetch metadata, returns
  `{"enabled":true,"sessionReady":true}` only when the gateway has valid
  activation configuration, a fixed service binding, and a verified short-lived
  session. Otherwise it returns both false, or denies a cross-origin request.
  This is not a provider-health or billing check.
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

## Required trusted issuer (not implemented)

This gateway cannot establish a real anonymous or customer identity by itself.
The upstream issuer must prove identity or anonymous abuse resistance on the
server, obtain explicit cloud-processing consent, assign a stable opaque UUIDv4
actor rather than trust a client-provided value, and rate-limit issuance and
refresh. For anonymous access, an approved server-side Turnstile verification
flow could supply abuse proof: verify the token against the actual registered
hostname and action, reject replay/failure, and prevent actor refresh from
bypassing per-actor quotas. A separate real verification and replay test is
mandatory. A client UUID, Origin, localStorage, unverified widget or synthetic
test cookie is not an authorization mechanism.

Use a separate, randomly generated 32-byte secret in server-only secure storage
as `BAR_ASSISTANT_SESSION_KEY` (canonical unpadded base64url, 43 characters).
The issuer may sign only verified claims, as follows:

- Cookie: `__Host-pour_bartender=v1.<payload>.<signature>`; set
  `Secure; HttpOnly; SameSite=Strict; Path=/; Max-Age=300` with **no** Domain.
- Payload: unpadded base64url of UTF-8 JSON with exactly these fields:
  `iss: "pourstl-bartender-session-v1"`, `aud: "https://pourstl.com"`,
  `sub: <stable opaque server-issued UUIDv4>`, `iat` and `exp` as integer Unix
  seconds (maximum five-minute lifetime; no future issuance),
  `consent: "cloud-bartender-v1"`, `abuse: "verified"`.
- Signature: unpadded canonical base64url HMAC-SHA256 of the ASCII
  `v1.<payload>` text with the 32 decoded secret bytes.
- Do not expose signing endpoints that accept client-supplied claims, place
  secrets in JavaScript, or set cookies based on unverified client tokens.
  Signatures are verified using WebCrypto. Duplicate cookies are rejected.
  Expiry is checked again immediately before dispatch.

Cookie status is a server proof, not a claim that the currently shipped website
has an issuer. Production Pages currently needs this issuer and all secrets
configured through its authorized secret store.

## Activation checklist

1. Confirm the actual trusted session-issuance, verification, refresh and consent
   design, including request/abuse controls and actor identity stability.
2. Confirm the existing Cloudflare project and add the narrowly scoped service
   binding to the named existing Worker. Store a separate high-entropy
   `BAR_ASSISTANT_GATEWAY_TOKEN` (32–512 printable non-space ASCII characters)
   matching the Worker bearer and the independent session-signing key. Verify
   neither is publicly exposed. No secrets in repository or static assets.
3. Review actual provider data-handling, retention, account telemetry/export
   and confirmed quota/cost. Apply the Worker privacy/quota gates; don't enable
   real inference from a synthetic test or an estimated price.
4. Only after approval set `BARTENDER_GATEWAY_ENABLED=true` for the verified
   canonical deployment, never indiscriminately for preview and production.
   Verify one real authorized test, unauthenticated refusal, replay, quota,
   failure fallback, disclosure and removal of the capability upon disable.
   Roll back by setting both gateway and Worker enable switches false.
5. Actual Cloudflare configuration and signed customer-session issuance are not
   verified by this source-only change.

## Offline tests

From `workers/bar-assistant`, use the existing pinned dependencies and run
`npm run typecheck && npm run format:check && npm test`. The suite compiles the
actual Pages functions with Wrangler and calls the actual bundled Worker and
SQLite Durable Object using Miniflare and synthetic signed sessions. The model
binding is a local stub, not a real provider. Nothing in the test needs an
account, widget, live URL, provider credential, or deployment.
