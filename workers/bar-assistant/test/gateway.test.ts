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
async function harness(target: string, init: RequestInit) {
  return mf.dispatchFetch("http://localhost/test", {
    method: "POST",
    body: JSON.stringify({ target, url, init }),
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
  for (const auth of [
    "",
    cookie(undefined, {}, Buffer.alloc(32, 14)),
    cookie(undefined, { exp: now() - 1 }),
    cookie(undefined, { iat: now() - 1000, exp: now() + 120 }),
    cookie(undefined, { iat: now() + 1 }),
    cookie(undefined, { aud: "https://other.example" }),
    cookie(undefined, { iss: "forged" }),
    cookie(undefined, { abuse: "pending" }),
    cookie(undefined, { consent: "no" }),
    cookie(undefined, { sub: "123" }),
    cookie() + "; " + cookie(),
  ])
    await expectError(await call("gateway", auth), 401, "Unauthorized");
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
