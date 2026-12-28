import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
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
  assert.match(source, /return \{ prompt \};/);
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
      sectionLines.slice(0, end === -1 ? undefined : end).filter(Boolean),
      ["enabled = false"],
      section,
    );
  }
});
