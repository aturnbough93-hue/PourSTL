import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { after, test } from "node:test";
import { fileURLToPath } from "node:url";
import { convertV4MiniflareOptions, Miniflare } from "miniflare";

const testToken = "local-test-token";
const question = "How much Campari goes into a Negroni?";
const body = JSON.stringify({
  question,
  conversationId: "538ab8a5-221d-40b5-98cd-179da28f4839",
});
const options = {
  modules: true,
  compatibilityDate: "2026-11-05",
  compatibilityFlags: ["nodejs_compat", "enable_abortsignal_rpc"],
};
const worker = {
  ...options,
  scriptPath: fileURLToPath(new URL("../dist/index.js", import.meta.url)),
  serviceBindings: { AI: { name: "model", entrypoint: "Model" } },
  durableObjects: {
    BAR_ASSISTANT_QUOTA: { className: "BartenderQuota", useSQLite: true },
  },
};
const configured = {
  BAR_ASSISTANT_TOKEN: testToken,
  BAR_ASSISTANT_ENABLED: "true",
  BAR_ASSISTANT_GLOBAL_REQUESTS: "20",
  BAR_ASSISTANT_GLOBAL_INPUT_BYTES: "100000",
  BAR_ASSISTANT_GLOBAL_OUTPUT_TOKENS: "20000",
  BAR_ASSISTANT_ACTOR_REQUESTS: "2",
  BAR_ASSISTANT_ACTOR_INPUT_BYTES: "10000",
  BAR_ASSISTANT_ACTOR_OUTPUT_TOKENS: "1100",
};
const mf = new Miniflare(
  convertV4MiniflareOptions({
    workers: [
      {
        ...worker,
        name: "assistant",
        bindings: configured,
      },
      { ...worker, name: "unconfigured", unsafeDirectSockets: [{}] },
      {
        ...worker,
        name: "disabled",
        bindings: { ...configured, BAR_ASSISTANT_ENABLED: "false" },
        unsafeDirectSockets: [{}],
      },
      {
        ...worker,
        name: "zero-limit",
        bindings: { ...configured, BAR_ASSISTANT_GLOBAL_REQUESTS: "0" },
        unsafeDirectSockets: [{}],
      },
      {
        ...worker,
        name: "missing-ledger",
        bindings: configured,
        durableObjects: {},
        unsafeDirectSockets: [{}],
      },
      {
        ...worker,
        name: "global-cap",
        bindings: { ...configured, BAR_ASSISTANT_GLOBAL_REQUESTS: "2" },
        unsafeDirectSockets: [{}],
      },
      {
        ...worker,
        name: "input-cap",
        bindings: { ...configured, BAR_ASSISTANT_ACTOR_INPUT_BYTES: "100" },
        unsafeDirectSockets: [{}],
      },
      {
        ...worker,
        name: "output-cap",
        bindings: { ...configured, BAR_ASSISTANT_ACTOR_OUTPUT_TOKENS: "549" },
        unsafeDirectSockets: [{}],
      },
      {
        ...options,
        name: "model",
        script: `
        import { WorkerEntrypoint } from "cloudflare:workers";

        export class Model extends WorkerEntrypoint {
          async run(model, input) {
            if (model !== "@cf/meta/llama-3.3-70b-instruct-fp8-fast") {
              throw new Error("Unexpected model");
            }
            const system = input.messages.find(({ role }) => role === "system")?.content;
            if (!system?.includes("PourSTL Bartender AI") || input.max_tokens !== 550 || input.tools !== undefined) {
              throw new Error("Unexpected unbounded model call");
            }
            const question = input.messages.find(({ role }) => role === "user")?.content;
            if (question === "Provider failure") {
              throw new Error("Private provider error: " + question);
            }
            if (question !== ${JSON.stringify(question)}) {
              throw new Error("Unexpected prompt");
            }
            return Response.json({ response: "Use one ounce of Campari." });
          }
        }

        export default {};
      `,
      },
    ],
  }),
);
after(() => mf.dispose());

const url = "http://localhost/v1/assistant/turn";
const gatewayHeaders = (actor = randomUUID(), requestId = randomUUID()) => ({
  authorization: `Bearer ${testToken}`,
  "content-type": "application/json",
  "X-Pour-Actor-ID": actor,
  "X-Pour-Request-ID": requestId,
  "X-Pour-Request-Day": new Date().toISOString().slice(0, 10),
});
const headers = gatewayHeaders();

test("returns a model answer and disables HTTP caching", async () => {
  const res = await mf.dispatchFetch(url, { method: "POST", body, headers });
  assert.equal(res.status, 200, await res.clone().text());
  assert.equal(res.headers.get("Cache-Control"), "no-store");
  assert.deepEqual(await res.json(), { answer: "Use one ounce of Campari." });
});

test("rejects unknown routes and wrong methods", async () => {
  const notFound = await mf.dispatchFetch("http://localhost/");
  assert.equal(notFound.status, 404);
  const wrongMethod = await mf.dispatchFetch(url);
  assert.equal(wrongMethod.status, 405);
  assert.equal(wrongMethod.headers.get("Allow"), "POST");
});

test("requires a configured token and valid credentials", async () => {
  const unconfigured = await mf.unsafeGetDirectURL("unconfigured");
  const unavailable = await fetch(new URL("/v1/assistant/turn", unconfigured), {
    method: "POST",
  });
  assert.equal(unavailable.status, 503);
  const unauthorized = await mf.dispatchFetch(url, {
    method: "POST",
    body,
    headers: { ...headers, authorization: "Bearer invalid" },
  });
  assert.equal(unauthorized.status, 401);
  assert.equal(unauthorized.headers.get("WWW-Authenticate"), "Bearer");
});

test("rejects invalid and oversized requests", async () => {
  for (const [input, expected] of [
    ["{", 400],
    [JSON.stringify({ question, conversationId: "user@example.invalid" }), 400],
    [body.replace(question, " ".repeat(2)), 400],
    [body.replace(question, "a".repeat(2_001)), 400],
    [" ".repeat(8_193), 413],
  ] as const) {
    const response = await mf.dispatchFetch(url, {
      method: "POST",
      headers,
      body: input,
    });
    assert.equal(response.status, expected);
  }
  const nonJson = await mf.dispatchFetch(url, {
    method: "POST",
    body,
    headers: { ...headers, "content-type": "text/plain" },
  });
  assert.equal(nonJson.status, 415);
});

test("keeps provider errors out of the response", async () => {
  const failedHeaders = gatewayHeaders();
  const res = await mf.dispatchFetch(url, {
    method: "POST",
    headers: failedHeaders,
    body: body.replace(question, "Provider failure"),
  });
  assert.equal(res.status, 502);
  assert.deepEqual(await res.json(), { error: "Assistant could not answer" });
  const replay = await mf.dispatchFetch(url, {
    method: "POST",
    headers: failedHeaders,
    body,
  });
  assert.equal(replay.status, 503);
});

test("default-off, absent/zero quota configuration fails closed before inference", async () => {
  for (const name of ["disabled", "zero-limit", "missing-ledger"]) {
    const target = await mf.unsafeGetDirectURL(name);
    const res = await fetch(new URL("/v1/assistant/turn", target), {
      method: "POST",
      headers: gatewayHeaders(),
      body,
    });
    assert.equal(res.status, 503);
  }
});

test("rejects spoofed context, missing headers and stale request day", async () => {
  for (const fields of [
    { "X-Pour-Actor-ID": "" },
    { "X-Pour-Request-ID": "fake" },
    { "X-Pour-Request-Day": "2000-01-01" },
    { authorization: "Bearer invalid" },
  ]) {
    const res = await mf.dispatchFetch(url, {
      method: "POST",
      body,
      headers: { ...gatewayHeaders(), ...fields },
    });
    assert.ok([400, 401].includes(res.status));
  }
  const invalid = await mf.dispatchFetch(url, {
    method: "POST",
    headers: gatewayHeaders(),
    body: JSON.stringify({
      question,
      conversationId: "538ab8a5-221d-40b5-98cd-179da28f4839",
      model: "arbitrary",
    }),
  });
  assert.equal(invalid.status, 400);
});

test("durable duplicate admission is atomic across concurrent requests and actors", async () => {
  const requestId = randomUUID();
  const results = await Promise.all(
    Array.from({ length: 5 }, () =>
      mf.dispatchFetch(url, {
        method: "POST",
        headers: gatewayHeaders(randomUUID(), requestId),
        body,
      }),
    ),
  );
  assert.equal(results.filter((r) => r.status === 200).length, 1);
  assert.equal(results.filter((r) => r.status === 503).length, 4);
  const repeat = await mf.dispatchFetch(url, {
    method: "POST",
    headers: gatewayHeaders(randomUUID(), requestId),
    body,
  });
  assert.equal(repeat.status, 503);
});

test("durable per-actor and global requests are reserved atomically", async () => {
  const actor = randomUUID();
  const perActor = await Promise.all(
    Array.from({ length: 4 }, () =>
      mf.dispatchFetch(url, {
        method: "POST",
        headers: gatewayHeaders(actor),
        body,
      }),
    ),
  );
  assert.equal(perActor.filter((r) => r.status === 200).length, 2);
  assert.equal(perActor.filter((r) => r.status === 503).length, 2);
  const target = await mf.unsafeGetDirectURL("global-cap");
  const global = await Promise.all(
    Array.from({ length: 4 }, () =>
      fetch(new URL("/v1/assistant/turn", target), {
        method: "POST",
        headers: gatewayHeaders(),
        body,
      }),
    ),
  );
  assert.equal(global.filter((r) => r.status === 200).length, 2);
  assert.equal(global.filter((r) => r.status === 503).length, 2);
});

test("durable input and output reservations include bounded model context", async () => {
  for (const name of ["input-cap", "output-cap"]) {
    const target = await mf.unsafeGetDirectURL(name);
    const res = await fetch(new URL("/v1/assistant/turn", target), {
      method: "POST",
      headers: gatewayHeaders(),
      body,
    });
    assert.equal(res.status, 503);
  }
});
