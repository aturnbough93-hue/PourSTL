import assert from "node:assert/strict";
import { createHmac, randomUUID } from "node:crypto";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { spawnSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import { after, test } from "node:test";
import { convertV4MiniflareOptions, Miniflare } from "miniflare";

const root = fileURLToPath(new URL("../../../", import.meta.url));
const bundle = mkdtempSync(join(tmpdir(), "pourstl-gateway-"));
const wrangler = fileURLToPath(
  new URL("../node_modules/.bin/wrangler", import.meta.url),
);
const config = readFileSync(join(root, "wrangler.toml"), "utf8");
assert.match(config, /BARTENDER_GATEWAY_ENABLED = "false"/);
assert.match(config, /BARTENDER_SESSION_ENABLED = "false"/);
const build = spawnSync(
  wrangler,
  [
    "pages",
    "functions",
    "build",
    "functions",
    "--outdir",
    bundle,
    "--project-directory",
    root,
    "--compatibility-date",
    "2026-11-05",
  ],
  {
    cwd: root,
    env: {
      ...process.env,
      WRANGLER_SEND_METRICS: "false",
      WRANGLER_WRITE_LOGS: "false",
    },
    encoding: "utf8",
  },
);
assert.equal(build.status, 0, build.stderr);

const TOKEN = "synthetic-bearer-for-miniflare-testing-only";
const KEY = Buffer.alloc(32, 119);
const origin = "https://pourstl.com";
const url = origin + "/api/bartender";
const name = "__Host-pour_bartender";
const now = () => Math.floor(Date.now() / 1000);
const today = () => new Date().toISOString().slice(0, 10);
const options = { modules: true, compatibilityDate: "2026-11-05" };
const configured = {
  BARTENDER_GATEWAY_ENABLED: "true",
  BAR_ASSISTANT_GATEWAY_TOKEN: TOKEN,
  BAR_ASSISTANT_SESSION_KEY: KEY.toString("base64url"),
};
const issuerConfigured = {
  ...configured,
  BARTENDER_SESSION_ENABLED: "true",
  BARTENDER_TURNSTILE_SITEKEY: "synthetic_sitekey_only",
  BARTENDER_TURNSTILE_SECRET: "synthetic_verifier_secret_only",
  BAR_ASSISTANT_ACTOR_KEY: Buffer.alloc(32, 82).toString("base64url"),
};
const gateway = {
  ...options,
  script: readFileSync(join(bundle, "index.js"), "utf8"),
  bindings: configured,
};
const worker = {
  ...options,
  compatibilityFlags: ["nodejs_compat", "enable_abortsignal_rpc"],
  scriptPath: fileURLToPath(new URL("../dist/index.js", import.meta.url)),
  serviceBindings: { AI: { name: "model", entrypoint: "Model" } },
  durableObjects: {
    BAR_ASSISTANT_QUOTA: { className: "BartenderQuota", useSQLite: true },
  },
  bindings: {
    BAR_ASSISTANT_TOKEN: TOKEN,
    BAR_ASSISTANT_ENABLED: "true",
    BAR_ASSISTANT_GLOBAL_REQUESTS: "100",
    BAR_ASSISTANT_GLOBAL_INPUT_BYTES: "100000",
    BAR_ASSISTANT_GLOBAL_OUTPUT_TOKENS: "100000",
    BAR_ASSISTANT_ACTOR_REQUESTS: "2",
    BAR_ASSISTANT_ACTOR_INPUT_BYTES: "10000",
    BAR_ASSISTANT_ACTOR_OUTPUT_TOKENS: "1100",
  },
};
const mf = new Miniflare(
  convertV4MiniflareOptions({
    workers: [
      {
        ...options,
        name: "harness",
        serviceBindings: {
          gateway: "gateway",
          disabled: "disabled",
          "no-binding": "no-binding",
          "bad-key": "bad-key",
          "bad-upstream": "bad-upstream",
          issuer: "issuer",
          "bad-issuer": "bad-issuer",
        },
        script: `export default { async fetch(request, env) { const {target,url,init}=await request.json(); return env[target].fetch(url, init); } };`,
      },
      {
        ...gateway,
        name: "gateway",
        serviceBindings: { BAR_ASSISTANT_SERVICE: "assistant" },
      },
      {
        ...gateway,
        name: "disabled",
        bindings: { ...configured, BARTENDER_GATEWAY_ENABLED: "false" },
        serviceBindings: { BAR_ASSISTANT_SERVICE: "assistant" },
      },
      { ...gateway, name: "no-binding" },
      {
        ...gateway,
        name: "bad-key",
        bindings: { ...configured, BAR_ASSISTANT_SESSION_KEY: "bad" },
        serviceBindings: { BAR_ASSISTANT_SERVICE: "assistant" },
      },
      {
        ...gateway,
        name: "bad-upstream",
        serviceBindings: { BAR_ASSISTANT_SERVICE: "bad-responder" },
      },
      {
        ...gateway,
        name: "issuer",
        bindings: issuerConfigured,
        serviceBindings: { BAR_ASSISTANT_SERVICE: "assistant" },
        outboundService: "siteverify",
      },
      {
        ...gateway,
        name: "bad-issuer",
        bindings: {
          ...issuerConfigured,
          BAR_ASSISTANT_ACTOR_KEY: issuerConfigured.BAR_ASSISTANT_SESSION_KEY,
        },
        serviceBindings: { BAR_ASSISTANT_SERVICE: "assistant" },
        outboundService: "siteverify",
      },
      {
        ...options,
        name: "siteverify",
        script: `
        const seen = new Set();
        export default { async fetch(request) {
          if (request.url !== "https://challenges.cloudflare.com/turnstile/v0/siteverify" || request.method !== "POST" || request.headers.get("content-type") !== "application/x-www-form-urlencoded") return new Response("wrong route", {status:500});
          const body = new URLSearchParams(await request.text());
          const token = body.get("response");
          if (body.get("secret") !== "synthetic_verifier_secret_only" || [...body.keys()].length !== 2 || !token) return new Response("wrong credentials or payload", {status:500});
          if (seen.has(token)) return Response.json({success:false,"error-codes":["timeout-or-duplicate"]});
          seen.add(token);
          if (token === "mock-redirect") return Response.redirect("https://forbidden.example/secret",302);
          if (token === "mock-invalid-json") return new Response("raw siteverify details", {headers:{"content-type":"application/json"}});
          if (token === "mock-huge") return Response.json({success:true,stuff:"x".repeat(10000)});
          if (token === "mock-string-true") return Response.json({success:"true"});
          if (token === "mock-failure") return Response.json({success:false});
          if (token === "mock-timeout") { await new Promise(resolve=>setTimeout(resolve,6500)); }
          return Response.json({success:true,hostname:token==="mock-wrong-host"?"evil.example":"pourstl.com",action:token==="mock-wrong-action"?"other":"bartender_session",challenge_ts:token==="mock-expired"?"2000-01-01T00:00:00Z":new Date().toISOString()});
        }};
      `,
      },
      { ...worker, name: "assistant" },
      {
        ...options,
        name: "bad-responder",
        script: `
    export default { async fetch(request) {
      const input = await request.json();
      if (input.question === "redirect") return Response.redirect("https://forbidden.example/secret", 302);
      if (input.question === "bad-json") return new Response("private upstream message", {headers:{"content-type":"application/json"}});
      if (input.question === "extra") return Response.json({answer:"fake", secret:"private"});
      if (input.question === "timeout") return Response.json({error:"private failure"}, {status:504});
      return Response.json({error:"private failure"}, {status:500});
    } };
  `,
      },
      {
        ...options,
        name: "model",
        script: `
    import { WorkerEntrypoint } from "cloudflare:workers";
    export class Model extends WorkerEntrypoint {
      async run(model, input) {
        if (model !== "@cf/meta/llama-3.3-70b-instruct-fp8-fast" || input.max_tokens !== 550 || input.tools !== undefined) throw new Error("bad model call");
        const question = input.messages.find(({role})=>role==="user")?.content;
        if (question === "Provider failure") throw new Error("secret raw provider error");
        if (question !== "How do I make a Negroni?") throw new Error("unexpected input");
        return Response.json({response:"Use one ounce each of gin, vermouth and Campari."});
      }
    }
    export default {};
  `,
      },
    ],
  }),
);
after(async () => {
  await mf.dispose();
  rmSync(bundle, { recursive: true, force: true });
});

function cookie(
  actor = randomUUID(),
  overrides: Record<string, unknown> = {},
  key = KEY,
) {
  const claims = {
    iss: "pourstl-bartender-session-v1",
    aud: origin,
    sub: actor,
    iat: now() - 1,
    exp: now() + 120,
    consent: "cloud-bartender-v1",
    abuse: "verified",
    ...overrides,
  };
  const body =
    "v1." + Buffer.from(JSON.stringify(claims)).toString("base64url");
  return (
    name +
    "=" +
    body +
    "." +
    createHmac("sha256", key).update(body).digest("base64url")
  );
}
const payload = (overrides: Record<string, unknown> = {}) => ({
  conversationId: randomUUID(),
  requestId: randomUUID(),
  requestDay: today(),
  question: "How do I make a Negroni?",
  ...overrides,
});
async function harness(target: string, init: RequestInit, requestUrl = url) {
  return mf.dispatchFetch("http://localhost/test", {
    method: "POST",
    body: JSON.stringify({ target, url: requestUrl, init }),
  });
}
async function call(
  target = "gateway",
  auth = cookie(),
  data = payload(),
  overrides: Record<string, string> = {},
) {
  return harness(target, {
    method: "POST",
    headers: {
      Origin: origin,
      "Sec-Fetch-Site": "same-origin",
      "Content-Type": "application/json",
      Cookie: auth,
      ...overrides,
    },
    body: JSON.stringify(data),
  });
}
async function status(
  target = "gateway",
  auth = cookie(),
  overrides: Record<string, string> = {},
) {
  return harness(target, {
    headers: { "Sec-Fetch-Site": "same-origin", Cookie: auth, ...overrides },
  });
}
async function expectError(
  response: Awaited<ReturnType<typeof harness>>,
  code: number,
  message: string,
) {
  assert.equal(response.status, code, await response.clone().text());
  assert.equal(response.headers.get("cache-control"), "no-store");
  assert.deepEqual(await response.json(), { error: message });
}

test("actual Pages capability is fail-closed without activation, binding or verified cookie", async () => {
  for (const [target, auth] of [
    ["disabled", cookie()],
    ["no-binding", cookie()],
    ["bad-key", cookie()],
    ["gateway", ""],
  ]) {
    const response = await status(target, auth);
    assert.equal(response.status, 200);
    assert.deepEqual(await response.json(), {
      enabled: false,
      sessionReady: false,
    });
  }
  const response = await status();
  assert.deepEqual(await response.json(), {
    enabled: true,
    sessionReady: true,
  });
  assert.equal(response.headers.get("cache-control"), "no-store");
  await expectError(await call("disabled"), 503, "Assistant unavailable");
  await expectError(await call("no-binding"), 503, "Assistant unavailable");
});
test("forged, expired, wrong issuer/audience or unverified session fails without calling Worker", async () => {
  const cases: [string, () => string][] = [
    ["missing", () => ""],
    ["wrong-signature", () => cookie(undefined, {}, Buffer.alloc(32, 14))],
    ["expired", () => cookie(undefined, { iat: now() - 120, exp: now() - 60 })],
    [
      "too-long",
      () => cookie(undefined, { iat: now() - 1000, exp: now() + 120 }),
    ],
    // Keep the future claim beyond ordinary test startup/clock-boundary delays.
    // The interval itself is otherwise valid, so only future issuance causes denial.
    [
      "future-iat",
      () => cookie(undefined, { iat: now() + 60, exp: now() + 180 }),
    ],
    [
      "wrong-audience",
      () => cookie(undefined, { aud: "https://other.example" }),
    ],
    ["wrong-issuer", () => cookie(undefined, { iss: "forged" })],
    ["unverified", () => cookie(undefined, { abuse: "pending" })],
    ["no-consent", () => cookie(undefined, { consent: "no" })],
    ["invalid-sub", () => cookie(undefined, { sub: "123" })],
    ["duplicate-cookie", () => cookie() + "; " + cookie()],
  ];
  for (const [label, makeAuth] of cases) {
    const response = await call("gateway", makeAuth());
    assert.equal(response.status, 401, label);
    await expectError(response, 401, "Unauthorized");
  }
});
test("cross-origin and unsupported methods blocked", async () => {
  await expectError(
    await call("gateway", cookie(), payload(), {
      Origin: "https://other.example",
    }),
    403,
    "Forbidden",
  );
  await expectError(
    await status("gateway", cookie(), { "Sec-Fetch-Site": "cross-site" }),
    403,
    "Forbidden",
  );
  await expectError(
    await harness("gateway", { method: "PUT" }),
    405,
    "Method not allowed",
  );
});
test("invalid request identity, day, shape or excessive size blocked", async () => {
  const auth = cookie();
  for (const data of [
    payload({ actorId: randomUUID() }),
    payload({ provider: "evil" }),
    payload({ requestId: "bad" }),
    payload({ requestDay: "2000-01-01" }),
    payload({ conversationId: "bad" }),
    payload({ question: " " }),
    payload({ question: "x".repeat(2001) }),
  ]) {
    await expectError(
      await call("gateway", auth, data),
      400,
      "Invalid request",
    );
  }
  await expectError(
    await call("gateway", auth, payload({ question: "x".repeat(9000) })),
    413,
    "Request too large",
  );
  await expectError(
    await call("gateway", auth, payload(), { "Content-Type": "text/plain" }),
    415,
    "Expected application/json",
  );
});
test("actual Worker accepts authorized gateway and suppresses forged actor/request headers; replay and quotas work", async () => {
  const actor = randomUUID(),
    auth = cookie(actor),
    request = payload();
  const fake = {
    Authorization: "Bearer attacker",
    "X-Pour-Actor-ID": randomUUID(),
    "X-Pour-Request-ID": randomUUID(),
    "X-Pour-Request-Day": "2000-01-01",
  };
  const response = await call("gateway", auth, request, fake);
  assert.equal(response.status, 200, await response.clone().text());
  assert.deepEqual(await response.json(), {
    answer: "Use one ounce each of gin, vermouth and Campari.",
  });
  // Reissue signed session for same actor; replay still denied.
  await expectError(
    await call("gateway", cookie(actor), request, {
      ...fake,
      "X-Pour-Actor-ID": randomUUID(),
    }),
    503,
    "Assistant unavailable",
  );
  assert.equal((await call("gateway", auth)).status, 200);
  await expectError(
    await call("gateway", auth, payload(), {
      ...fake,
      "X-Pour-Actor-ID": randomUUID(),
    }),
    503,
    "Assistant unavailable",
  );
  // Another verified actor can use the same client-generated UUID independently.
  assert.equal((await call("gateway", cookie(), request)).status, 200);
});
test("concurrent same idempotency key yields one provider admission", async () => {
  const auth = cookie(),
    data = payload();
  const responses = await Promise.all(
    Array.from({ length: 5 }, () => call("gateway", auth, data)),
  );
  assert.equal(
    responses.filter((response) => response.status === 200).length,
    1,
  );
  assert.equal(
    responses.filter((response) => response.status === 503).length,
    4,
  );
});
test("provider error and malformed or redirect upstream replies never leak details", async () => {
  await expectError(
    await call("gateway", cookie(), payload({ question: "Provider failure" })),
    502,
    "Assistant could not answer",
  );
  for (const question of ["redirect", "bad-json", "extra", "failure"]) {
    await expectError(
      await call("bad-upstream", cookie(), payload({ question })),
      502,
      "Assistant could not answer",
    );
  }
  await expectError(
    await call("bad-upstream", cookie(), payload({ question: "timeout" })),
    504,
    "Assistant unavailable",
  );
});

const issueUrl = origin + "/api/bartender-session";
const edgeIP = "203.0.113.10";
const challenge = (overrides: Record<string, unknown> = {}) => ({
  turnstileToken: "mock-" + randomUUID(),
  consent: "cloud-bartender-v1",
  ...overrides,
});
async function issue(
  target = "issuer",
  data = challenge(),
  headers: Record<string, string> = {},
  requestUrl = issueUrl,
) {
  return harness(
    target,
    {
      method: "POST",
      headers: {
        Origin: origin,
        "Sec-Fetch-Site": "same-origin",
        "Content-Type": "application/json",
        "CF-Connecting-IP": edgeIP,
        ...headers,
      },
      body: JSON.stringify(data),
    },
    requestUrl,
  );
}
function issuedCookie(response: Awaited<ReturnType<typeof harness>>) {
  const cookie = response.headers.get("set-cookie");
  assert.ok(cookie);
  assert.match(
    cookie,
    /^__Host-pour_bartender=v1\.[^.]+\.[^.]+; Secure; HttpOnly; SameSite=Strict; Path=\/; Max-Age=\d+$/,
  );
  const [value] = cookie.split(";");
  assert.ok(!cookie.includes(edgeIP));
  return value;
}
test("challenge readiness is public-only, canonical and default-off", async () => {
  for (const target of ["gateway", "disabled", "bad-issuer"]) {
    const res = await status(target, "", { "CF-Connecting-IP": edgeIP });
    assert.deepEqual(await res.json(), { enabled: false, sessionReady: false });
  }
  let res = await status("issuer", "", { "CF-Connecting-IP": edgeIP });
  assert.deepEqual(await res.json(), {
    enabled: false,
    sessionReady: false,
    challengeReady: true,
    sitekey: issuerConfigured.BARTENDER_TURNSTILE_SITEKEY,
  });
  assert.equal(res.headers.get("cache-control"), "no-store");
  res = await status("issuer", "");
  assert.deepEqual(await res.json(), { enabled: false, sessionReady: false });
  await expectError(await issue("gateway"), 503, "Assistant unavailable");
  await expectError(await issue("bad-issuer"), 503, "Assistant unavailable");
});
test("issuer requires same-origin explicit consent, strict shape and edge identity", async () => {
  await expectError(
    await issue("issuer", challenge(), { Origin: "https://evil.example" }),
    403,
    "Forbidden",
  );
  await expectError(
    await issue(
      "issuer",
      challenge(),
      {},
      "https://preview.pages.dev/api/bartender-session",
    ),
    403,
    "Forbidden",
  );
  for (const data of [
    challenge({ consent: false }),
    challenge({ turnstileToken: "" }),
    challenge({ turnstileToken: "x".repeat(2049) }),
    challenge({ actorId: randomUUID() }),
    challenge({ turnstileToken: "something bad" }),
    challenge({ turnstileToken: "x".repeat(5000) }),
  ])
    await expectError(await issue("issuer", data), 400, "Invalid request");
  for (const ip of [
    "",
    "not-ip",
    "1.2.3.4, 5.6.7.8",
    "256.1.1.1",
    "1.02.3.4",
    "fe80::1%eth0",
  ])
    await expectError(
      await issue("issuer", challenge(), { "CF-Connecting-IP": ip }),
      503,
      "Assistant unavailable",
    );
  await expectError(
    await issue("issuer", challenge(), { "Content-Type": "text/plain" }),
    415,
    "Expected application/json",
  );
});
test("successful real Pages issuer cookie is accepted by actual gateway; refresh and IP normalization do not reset quotas", async () => {
  const first = await issue();
  assert.equal(first.status, 200, await first.clone().text());
  const auth = issuedCookie(first);
  assert.deepEqual(await first.json(), { sessionReady: true });
  const claims = JSON.parse(
    Buffer.from(auth.split(".")[1], "base64url").toString(),
  );
  assert.equal(claims.iss, "pourstl-bartender-session-v1");
  assert.equal(claims.consent, "cloud-bartender-v1");
  assert.equal(claims.abuse, "verified");
  assert.ok(claims.exp - claims.iat > 0 && claims.exp - claims.iat <= 300);
  assert.deepEqual(await (await status("issuer", auth)).json(), {
    enabled: true,
    sessionReady: true,
  });
  const firstTurn = await call("issuer", auth);
  assert.equal(firstTurn.status, 200, await firstTurn.clone().text());
  const second = await issue("issuer", challenge(), {
    "CF-Connecting-IP": "::ffff:203.0.113.10",
  });
  assert.equal(second.status, 200);
  const auth2 = issuedCookie(second);
  const refreshed = JSON.parse(
    Buffer.from(auth2.split(".")[1], "base64url").toString(),
  );
  assert.equal(refreshed.sub, claims.sub);
  assert.equal((await call("issuer", auth2)).status, 200);
  const third = await issue();
  assert.equal(third.status, 200);
  await expectError(
    await call("issuer", issuedCookie(third)),
    503,
    "Assistant unavailable",
  );
  const v6a = issuedCookie(
    await issue("issuer", challenge(), {
      "CF-Connecting-IP": "2001:db8:1234:0056::1",
    }),
  );
  const v6b = issuedCookie(
    await issue("issuer", challenge(), {
      "CF-Connecting-IP": "2001:db8:1234:56:ab::2",
    }),
  );
  const v6c = issuedCookie(
    await issue("issuer", challenge(), {
      "CF-Connecting-IP": "2001:db8:1234:57::1",
    }),
  );
  const actor = (value: string) =>
    JSON.parse(Buffer.from(value.split(".")[1], "base64url").toString()).sub;
  assert.equal(actor(v6a), actor(v6b));
  assert.notEqual(actor(v6a), actor(v6c));
});
test("Siteverify rejects invalid, duplicate, wrong hostname/action and expired tokens; never emits raw upstream data", async () => {
  for (const token of [
    "mock-failure",
    "mock-wrong-host",
    "mock-wrong-action",
    "mock-expired",
  ]) {
    const res = await issue("issuer", challenge({ turnstileToken: token }));
    assert.equal(res.headers.get("set-cookie"), null);
    await expectError(res, 401, "Verification required");
  }
  for (const token of [
    "mock-invalid-json",
    "mock-huge",
    "mock-string-true",
    "mock-redirect",
  ]) {
    const res = await issue("issuer", challenge({ turnstileToken: token }));
    assert.equal(res.headers.get("set-cookie"), null);
    await expectError(res, 503, "Assistant unavailable");
  }
  const token = challenge();
  const results = await Promise.all(
    Array.from({ length: 5 }, () => issue("issuer", token)),
  );
  assert.equal(results.filter((result) => result.status === 200).length, 1);
  assert.equal(results.filter((result) => result.status === 401).length, 4);
  for (const result of results.filter((result) => result.status !== 200))
    assert.equal(result.headers.get("set-cookie"), null);
});
test("Siteverify timeout is bounded and fail-closed", async () => {
  const before = Date.now();
  const res = await issue(
    "issuer",
    challenge({ turnstileToken: "mock-timeout" }),
  );
  assert.equal(res.headers.get("set-cookie"), null);
  await expectError(res, 503, "Assistant unavailable");
  assert.ok(Date.now() - before < 6400);
});
