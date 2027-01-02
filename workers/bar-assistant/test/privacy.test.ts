import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createHash } from "node:crypto";
import { test } from "node:test";

const source = readFileSync(
  new URL("../src/index.ts", import.meta.url),
  "utf8",
);
const config = readFileSync(
  new URL("../wrangler.toml", import.meta.url),
  "utf8",
);

test("model call opts out of payload and application telemetry", () => {
  assert.match(source, /await generateText\(\{/);
  assert.match(
    source,
    /telemetry:\s*\{\s*isEnabled: false,\s*recordInputs: false,\s*recordOutputs: false,\s*\}/,
  );
  assert.doesNotMatch(
    source,
    /wrapAISDK|registerTelemetry|runtimeContext|storeMessages|storeTools|console\./,
  );
  assert.match(source, /await infer\(turn.input, actor\)/);
  assert.match(source, /prompt: question/);
  assert.match(source, /onWarning:\s*\(\) => \{\}/);
});

test("wrangler disables observability, logs and traces explicitly", () => {
  for (const section of [
    "observability",
    "observability.logs",
    "observability.traces",
  ]) {
    const lines = config.split(/\r?\n/);
    const start = lines.indexOf("[" + section + "]");
    assert.notEqual(start, -1, section);
    const sectionLines = lines.slice(start + 1);
    const end = sectionLines.findIndex((line) => line.startsWith("["));
    assert.deepEqual(
      sectionLines
        .slice(0, end === -1 ? undefined : end)
        .filter((line) => line && !line.startsWith("#")),
      ["enabled = false"],
      section,
    );
  }
});

test("production default is disabled and OmniAgent policy blob is exact", () => {
  assert.match(config, /BAR_ASSISTANT_ENABLED = "false"/);
  const bytes = readFileSync(
    new URL("../src/bartender-inference.mjs", import.meta.url),
  );
  const blob = createHash("sha1")
    .update("blob " + bytes.length + "\0")
    .update(bytes)
    .digest("hex");
  assert.equal(blob, "64007f9748141d2d3c299110f9e72fa45007c334");
});
