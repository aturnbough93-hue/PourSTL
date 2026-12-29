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
const bundle = mkdtempSync(join(tmpdir(), "pourstl-agent-gateway-"));
const build = spawnSync(
  fileURLToPath(new URL("../node_modules/.bin/wrangler", import.meta.url)),
  // prettier-ignore
  ["pages", "functions", "build", "functions", "--outdir", bundle, "--project-directory", root, "--compatibility-date", "2026-11-05"],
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
const url = origin + "/api/bartender-agent";
const today = () => new Date().toISOString().slice(0, 10);
const options = { modules: true, compatibilityDate: "2026-11-05" };
const configured = {
  BARTENDER_AGENT_ENABLED: "true",
  BARTENDER_GATEWAY_ENABLED: "true",
  BAR_ASSISTANT_GATEWAY_TOKEN: TOKEN,
  BAR_ASSISTANT_SESSION_KEY: KEY.toString("base64url"),
};
const gateway = {
  ...options,
  script: readFileSync(join(bundle, "index.js"), "utf8"),
  bindings: configured,
  serviceBindings: { BAR_ASSISTANT_SERVICE: "assistant" },
};
const mf = new Miniflare(
  convertV4MiniflareOptions({
    workers: [
      {
        ...options,
        name: "harness",
        serviceBindings: {
          gateway: "gateway",
          "agent-off": "agent-off",
          "gateway-off": "gateway-off",
          echo: "echo",
          odd: "odd",
        },
        script: `export default { async fetch(request, env) { const {target,url,init}=await request.json(); return env[target].fetch(url, init); } };`,
      },
      { ...gateway, name: "gateway" },
      {
        ...gateway,
        name: "agent-off",
        bindings: { ...configured, BARTENDER_AGENT_ENABLED: "false" },
      },
      {
        ...gateway,
        name: "gateway-off",
        bindings: { ...configured, BARTENDER_GATEWAY_ENABLED: "false" },
      },
      {
        ...gateway,
        name: "echo",
        serviceBindings: { BAR_ASSISTANT_SERVICE: "echo-worker" },
      },
      {
        ...gateway,
        name: "odd",
        serviceBindings: { BAR_ASSISTANT_SERVICE: "odd-worker" },
      },
      {
        ...options,
        name: "echo-worker",
        script: `export default { async fetch(request) { return Response.json({ answer: JSON.stringify({ url: request.url, headers: Object.fromEntries(request.headers), body: await request.json() }) }); } };`,
      },
      {
        ...options,
        name: "odd-worker",
        script: `
        const replies = {
          both: { answer: "Hi", calls: [] }, secret: { answer: "Hi", secret: "x" }, number: { answer: 5 }, empty: { answer: " " },
          long: { answer: "x".repeat(4001) }, control: { answer: "Hi\\u202e" }, none: { calls: [] }, many: { calls: Array(7).fill({ name: "find_drinks", input: {} }) },
          shape: { calls: [{ name: "find_drinks" }] }, extra: { calls: [{ name: "find_drinks", input: {}, id: "1" }] }, text: { calls: [{ name: "find_drinks", input: "gin" }] },
          big: { calls: [{ name: "find_drinks", input: { search: "x".repeat(70000) } }] },
        };
        export default { async fetch(request) {
          const { question } = await request.json();
          if (question === "redirect") return Response.redirect("https://forbidden.example/", 302);
          if (question === "busy") return Response.json({ error: "private" }, { status: 503 });
          if (question === "late") return Response.json({ error: "private" }, { status: 504 });
          if (question === "broken") return new Response("private {", { headers: { "content-type": "application/json" } });
          return Response.json(replies[question]);
        } };`,
      },
      {
        ...options,
        name: "assistant",
        compatibilityFlags: ["nodejs_compat", "enable_abortsignal_rpc"],
        scriptPath: fileURLToPath(new URL("../dist/index.js", import.meta.url)),
        serviceBindings: { AI: { name: "model", entrypoint: "Model" } },
        durableObjects: {
          BAR_ASSISTANT_QUOTA: { className: "BartenderQuota", useSQLite: true },
        },
        bindings: {
          BAR_ASSISTANT_TOKEN: TOKEN,
          BAR_ASSISTANT_ENABLED: "true",
          BAR_ASSISTANT_GLOBAL_REQUESTS: "50",
          BAR_ASSISTANT_GLOBAL_INPUT_BYTES: "2000000",
          BAR_ASSISTANT_GLOBAL_OUTPUT_TOKENS: "100000",
          BAR_ASSISTANT_ACTOR_REQUESTS: "3",
          BAR_ASSISTANT_ACTOR_INPUT_BYTES: "200000",
          BAR_ASSISTANT_ACTOR_OUTPUT_TOKENS: "5000",
        },
      },
      {
        ...options,
        name: "model",
        script: `
        import { WorkerEntrypoint } from "cloudflare:workers";
        export class Model extends WorkerEntrypoint {
          async run(model, input) {
            const done = input.messages.at(-1).role === "tool";
            const message = done ? { content: "Added gin." } : { content: null, tool_calls: [{ id: "x", type: "function", function: { name: "add_to_bar", arguments: '{"items":["gin"]}' } }] };
            return Response.json({ choices: [{ index: 0, finish_reason: done ? "stop" : "tool_calls", message: { role: "assistant", ...message } }] });
          }
        }
        export default {};`,
      },
    ],
  }),
);
after(async () => {
  await mf.dispose();
  rmSync(bundle, { recursive: true, force: true });
});

function cookie(actor: string = randomUUID(), seconds = 120) {
  const now = Math.floor(Date.now() / 1000);
  const claims = {
    iss: "pourstl-bartender-session-v1",
    aud: origin,
    sub: actor,
    iat: now - 1,
    exp: now + seconds,
    consent: "cloud-bartender-v1",
    abuse: "verified",
  };
  const signed =
    "v1." + Buffer.from(JSON.stringify(claims)).toString("base64url");
  return `__Host-pour_bartender=${signed}.${createHmac("sha256", KEY).update(signed).digest("base64url")}`;
}
const turn = (question = "Add gin", extra: object = {}) => ({
  question,
  history: [],
  bar: {
    stocked: [],
    shopping: [],
    favorites: [],
    own_recipes: [],
    open_recipe: "Negroni",
    servings: 1,
    unit: "oz",
    timer_seconds: 0,
    can_make: 0,
    recipes: 708,
  },
  rounds: [],
  ...extra,
});
const body = (value: unknown = turn(), extra: object = {}) => ({
  consent: "bar-agent-v1",
  requestId: randomUUID() as string,
  requestDay: today(),
  turn: value,
  ...extra,
});
const headers = (extra: Record<string, string> = {}) => ({
  Origin: origin,
  "Sec-Fetch-Site": "same-origin",
  "Content-Type": "application/json",
  Cookie: cookie(),
  ...extra,
});
const send = (
  target: string,
  init: { method?: string; headers?: object; body?: string },
  address = url,
) =>
  mf.dispatchFetch("https://harness.test/", {
    method: "POST",
    body: JSON.stringify({ target, url: address, init }),
  });
const post = (
  target: string,
  value: unknown = body(),
  head: object = headers(),
) =>
  send(target, {
    method: "POST",
    headers: head,
    body: typeof value === "string" ? value : JSON.stringify(value),
  });

test("the agent ships switched off and says so without a session", async () => {
  assert.match(
    readFileSync(join(root, "wrangler.toml"), "utf8"),
    /^BARTENDER_AGENT_ENABLED = "false"$/m,
  );
  const look = { headers: { "Sec-Fetch-Site": "same-origin" } };
  for (const [target, agent] of [
    ["gateway", true],
    ["agent-off", false],
    ["gateway-off", false],
  ] as const) {
    const response = await send(target, look);
    assert.equal(response.status, 200);
    assert.equal(response.headers.get("Cache-Control"), "no-store");
    assert.deepEqual(await response.json(), { agent });
  }
  assert.equal((await post("agent-off")).status, 503);
  assert.equal((await post("gateway-off")).status, 503);
});

test("only this site, a verified session and the bar consent are accepted", async () => {
  assert.equal((await send("gateway", { headers: {} })).status, 403);
  assert.equal(
    (await post("gateway", body(), headers({ Origin: "https://evil.example" })))
      .status,
    403,
  );
  assert.equal(
    (await send("gateway", { method: "POST", headers: headers() }, url + "?x"))
      .status,
    403,
  );
  assert.equal(
    (await send("gateway", { method: "PUT", headers: headers() })).status,
    405,
  );
  for (const value of ["", cookie() + "x", cookie(undefined, -5)])
    assert.equal(
      (await post("gateway", body(), headers({ Cookie: value }))).status,
      401,
    );
  assert.equal(
    (await post("gateway", body(), headers({ "Content-Type": "text/plain" })))
      .status,
    415,
  );
  for (const value of [
    "{",
    { ...body(), consent: "cloud-bartender-v1" },
    { ...body(), consent: undefined },
    { ...body(), requestId: "fake" },
    { ...body(), requestDay: "2000-01-01" },
    { ...body(), extra: true },
    { ...body(), turn: "Add gin" },
    { ...body(), turn: { question: "Add gin" } },
  ])
    assert.equal((await post("gateway", value)).status, 400);
  assert.equal(
    (await post("gateway", body(turn("x".repeat(40_000))))).status,
    413,
  );
});

test("the Worker gets the turn and fresh headers, never the visitor's", async () => {
  const actor = randomUUID();
  const value = body(turn("Hi"));
  const response = await post(
    "echo",
    value,
    headers({
      Cookie: cookie(actor),
      Authorization: "Bearer mine",
      "X-Test": "1",
    }),
  );
  const { answer } = (await response.json()) as { answer: string };
  const got = JSON.parse(answer);
  assert.equal(got.url, "https://assistant.pourstl.com/v1/assistant/agent");
  assert.deepEqual(got.body, value.turn);
  assert.equal(got.headers.authorization, "Bearer " + TOKEN);
  assert.equal(got.headers["x-pour-actor-id"], actor);
  assert.equal(got.headers["x-pour-request-day"], today());
  assert.match(got.headers["x-pour-request-id"], /^[0-9a-f-]{36}$/);
  assert.notEqual(got.headers["x-pour-request-id"], value.requestId);
  for (const name of ["cookie", "origin", "x-test"])
    assert.equal(got.headers[name], undefined, name);
});

test("only a plain answer or a short list of tool requests comes back", async () => {
  for (const question of [
    "both",
    "secret",
    "number",
    "empty",
    "long",
    "control",
    "none",
    "many",
    "shape",
    "extra",
    "text",
    "big",
    "redirect",
    "broken",
  ]) {
    const response = await post("odd", body(turn(question)));
    assert.equal(response.status, 502, question);
    assert.deepEqual(await response.json(), {
      error: "Assistant could not answer",
    });
  }
  assert.equal((await post("odd", body(turn("busy")))).status, 503);
  assert.equal((await post("odd", body(turn("late")))).status, 504);
});

test("a request runs from page to model and back, and counts against the visitor", async () => {
  const head = headers({ Cookie: cookie(randomUUID()) });
  const first = await post("gateway", body(), head);
  const calls = [{ name: "add_to_bar", input: { items: ["gin"] } }];
  assert.deepEqual(await first.json(), { calls });
  const rounds = [[{ ...calls[0], result: { added: ["Gin"] } }]];
  const repeated = body(turn("Add gin", { rounds }));
  const second = await post("gateway", repeated, head);
  assert.deepEqual(await second.json(), { answer: "Added gin." });
  assert.equal((await post("gateway", repeated, head)).status, 503);
  assert.equal((await post("gateway", body(), head)).status, 200);
  assert.equal((await post("gateway", body(), head)).status, 503);
});
