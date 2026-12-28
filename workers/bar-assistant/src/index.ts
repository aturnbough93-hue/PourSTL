import { createHash, timingSafeEqual } from "node:crypto";
import { generateText } from "ai";
import { createAI, type AISettings } from "agents/models/ai-sdk";
import { createBartenderInference } from "./bartender-inference.mjs";
import {
  configuredLimits,
  reserveQuota,
  providerId,
  utcDay,
  uuidV4,
  type QuotaEnv,
  type QuotaNamespace,
  type TrustedActor,
} from "./quota.ts";
export { BartenderQuota } from "./quota.ts";

interface Env extends QuotaEnv {
  AI: NonNullable<AISettings["binding"]>;
  BAR_ASSISTANT_TOKEN?: string;
  BAR_ASSISTANT_QUOTA?: QuotaNamespace;
}

const modelId = "@cf/meta/llama-3.3-70b-instruct-fp8-fast";
const maxBodyBytes = 8_192;

function json(data: object, status = 200, headers?: Record<string, string>) {
  return Response.json(data, {
    status,
    headers: { "Cache-Control": "no-store", ...headers },
  });
}

function authorized(header: string | null, token: string) {
  const credential = header?.match(/^Bearer (\S+)$/i)?.[1];
  if (!credential) return false;

  const expected = createHash("sha256").update(token).digest();
  const provided = createHash("sha256").update(credential).digest();
  return timingSafeEqual(expected, provided);
}

async function readTurn(request: Request) {
  const reader = request.body?.getReader();
  if (!reader) return null;

  const body = new Uint8Array(maxBodyBytes);
  let length = 0;
  try {
    for (;;) {
      const { done, value } = await reader.read();
      if (done) break;
      if (length + value.byteLength > maxBodyBytes) {
        void reader.cancel().catch(() => {});
        return "too-large";
      }
      body.set(value, length);
      length += value.byteLength;
    }

    return {
      input: JSON.parse(
        new TextDecoder("utf-8", { fatal: true }).decode(
          body.subarray(0, length),
        ),
      ) as unknown,
    };
  } catch {
    return null;
  } finally {
    reader.releaseLock();
  }
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    if (new URL(request.url).pathname !== "/v1/assistant/turn") {
      return json({ error: "Not found" }, 404);
    }
    if (request.method !== "POST") {
      return json({ error: "Method not allowed" }, 405, { Allow: "POST" });
    }
    if (!env.BAR_ASSISTANT_TOKEN) {
      return json({ error: "Assistant unavailable" }, 503);
    }
    if (
      !authorized(request.headers.get("Authorization"), env.BAR_ASSISTANT_TOKEN)
    ) {
      return json({ error: "Unauthorized" }, 401, {
        "WWW-Authenticate": "Bearer",
      });
    }
    const quota = env.BAR_ASSISTANT_QUOTA;
    if (!configuredLimits(env) || !quota || !env.AI)
      return json({ error: "Assistant unavailable" }, 503);
    const actorId = request.headers.get("X-Pour-Actor-ID");
    const requestId = request.headers.get("X-Pour-Request-ID");
    const day = request.headers.get("X-Pour-Request-Day");
    if (
      !actorId ||
      !uuidV4.test(actorId) ||
      !requestId ||
      !uuidV4.test(requestId) ||
      day !== utcDay()
    ) {
      return json({ error: "Invalid gateway context" }, 400);
    }
    const actor: TrustedActor = {
      actorId: actorId.toLowerCase(),
      requestId: requestId.toLowerCase(),
      day,
    };
    const mediaType = request.headers.get("Content-Type")?.split(";")[0].trim();
    if (mediaType?.toLowerCase() !== "application/json") {
      return json({ error: "Expected application/json" }, 415);
    }

    const turn = await readTurn(request);
    if (turn === "too-large") return json({ error: "Request too large" }, 413);
    if (!turn) return json({ error: "Invalid request" }, 400);

    try {
      const workersAI = createAI({ binding: env.AI });
      const infer = createBartenderInference<TrustedActor>({
        authorize: (context, { signal }) =>
          context === actor && !signal.aborted && context.day === utcDay(),
        reserve: (context, reservation) =>
          reserveQuota(quota, context, reservation),
        primary: {
          id: providerId,
          async call({ system, question, maxOutputTokens, signal }) {
            const { text } = await generateText({
              model: workersAI(modelId),
              system,
              prompt: question,
              maxOutputTokens,
              abortSignal: signal,
              maxRetries: 0,
              onWarning: () => {},
              telemetry: {
                isEnabled: false,
                recordInputs: false,
                recordOutputs: false,
              },
            });
            return { status: "ok", text };
          },
        },
      });
      const result = await infer(turn.input, actor);
      if (result.ok) return json({ answer: result.answer });
      if (result.code === "invalid_request")
        return json({ error: "Invalid request" }, 400);
      if (result.code === "denied") return json({ error: "Unauthorized" }, 401);
      if (result.code === "quota_unavailable")
        return json({ error: "Assistant unavailable" }, 503);
      if (result.code === "timeout")
        return json({ error: "Assistant unavailable" }, 504);
    } catch {
      // Do not expose provider or ledger errors.
    }
    return json({ error: "Assistant could not answer" }, 502);
  },
};
