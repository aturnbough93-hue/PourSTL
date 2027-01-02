import { LIMITS } from "./bartender-inference.mjs";

export const uuidV4 =
  /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
export const providerId = "workers-ai";
export const agentProviderId = "workers-ai-agent";
// The most one call on each route may reserve. An agent call also carries the
// tool list, the bar's names and earlier tool results.
export const agentCharge = { inputBytes: 65_536, outputTokens: 800 };
const routes = new Map([
  [
    providerId,
    {
      inputBytes: LIMITS.questionBytes + 2048,
      outputTokens: LIMITS.outputTokens,
    },
  ],
  [agentProviderId, agentCharge],
]);
export const utcDay = () => new Date().toISOString().slice(0, 10);

type Usage = { requests: number; inputBytes: number; outputTokens: number };
type Limits = { global: Usage; actor: Usage };
export interface QuotaEnv {
  BAR_ASSISTANT_ENABLED?: string;
  BAR_ASSISTANT_GLOBAL_REQUESTS?: string;
  BAR_ASSISTANT_GLOBAL_INPUT_BYTES?: string;
  BAR_ASSISTANT_GLOBAL_OUTPUT_TOKENS?: string;
  BAR_ASSISTANT_ACTOR_REQUESTS?: string;
  BAR_ASSISTANT_ACTOR_INPUT_BYTES?: string;
  BAR_ASSISTANT_ACTOR_OUTPUT_TOKENS?: string;
}
const validInteger = (value: unknown, max: number) =>
  typeof value === "number" &&
  Number.isSafeInteger(value) &&
  value > 0 &&
  value <= max;
const parseLimit = (value: unknown, max: number) => {
  if (typeof value !== "string" || !/^[1-9][0-9]{0,9}$/.test(value))
    return null;
  const number = Number(value);
  return validInteger(number, max) ? number : null;
};

export function configuredLimits(env: QuotaEnv): Limits | null {
  if (env.BAR_ASSISTANT_ENABLED !== "true") return null;
  // Upper bounds limit ledger size/arithmetic, NOT estimates of provider free quota.
  const gr = parseLimit(env.BAR_ASSISTANT_GLOBAL_REQUESTS, 10_000);
  const gi = parseLimit(env.BAR_ASSISTANT_GLOBAL_INPUT_BYTES, 100_000_000);
  const go = parseLimit(env.BAR_ASSISTANT_GLOBAL_OUTPUT_TOKENS, 10_000_000);
  const ar = parseLimit(env.BAR_ASSISTANT_ACTOR_REQUESTS, 10_000);
  const ai = parseLimit(env.BAR_ASSISTANT_ACTOR_INPUT_BYTES, 100_000_000);
  const ao = parseLimit(env.BAR_ASSISTANT_ACTOR_OUTPUT_TOKENS, 10_000_000);
  if (!gr || !gi || !go || !ar || !ai || !ao || ar > gr || ai > gi || ao > go)
    return null;
  return {
    global: { requests: gr, inputBytes: gi, outputTokens: go },
    actor: { requests: ar, inputBytes: ai, outputTokens: ao },
  };
}

interface LedgerTransaction {
  get<T>(key: string): Promise<T | undefined>;
  put<T>(key: string, value: T): Promise<void>;
}
interface LedgerStorage extends LedgerTransaction {
  transaction<T>(fn: (txn: LedgerTransaction) => Promise<T>): Promise<T>;
  setAlarm(timestamp: number): Promise<void>;
  deleteAll(): Promise<void>;
}
interface LedgerState {
  storage: LedgerStorage;
}
export interface QuotaNamespace {
  idFromName(name: string): unknown;
  get(id: unknown): { fetch(request: Request): Promise<Response> };
}

const zero = (): Usage => ({ requests: 0, inputBytes: 0, outputTokens: 0 });
const validUsage = (value: Usage) =>
  value &&
  [value.requests, value.inputBytes, value.outputTokens].every(
    (n) => Number.isSafeInteger(n) && n >= 0,
  );
function add(prior: Usage, charge: Usage, limit: Usage): Usage | null {
  if (!validUsage(prior)) return null;
  const next = {
    requests: prior.requests + charge.requests,
    inputBytes: prior.inputBytes + charge.inputBytes,
    outputTokens: prior.outputTokens + charge.outputTokens,
  };
  if (
    !validUsage(next) ||
    next.requests > limit.requests ||
    next.inputBytes > limit.inputBytes ||
    next.outputTokens > limit.outputTokens
  )
    return null;
  return next;
}

export type TrustedActor = { actorId: string; requestId: string; day: string };
export type Reservation = {
  providerId: string;
  inputBytes: number;
  maxOutputTokens: number;
  signal: AbortSignal;
};
export async function reserveQuota(
  namespace: QuotaNamespace,
  actor: TrustedActor,
  reservation: Reservation,
) {
  if (reservation.signal.aborted || actor.day !== utcDay()) return false;
  const stub = namespace.get(namespace.idFromName("bartender-v1:" + actor.day));
  const response = await stub.fetch(
    new Request("https://quota.internal/reserve", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        ...actor,
        providerId: reservation.providerId,
        inputBytes: reservation.inputBytes,
        maxOutputTokens: reservation.maxOutputTokens,
      }),
      signal: reservation.signal,
    }),
  );
  return (
    !reservation.signal.aborted &&
    actor.day === utcDay() &&
    response.status === 204
  );
}

// Namespace binding only; never registered as a public HTTP route. A single
// object per UTC day serializes both global and actor counters atomically.
export class BartenderQuota {
  private readonly storage: LedgerStorage;
  constructor(
    state: LedgerState,
    private readonly env: QuotaEnv,
  ) {
    this.storage = state.storage;
  }
  async fetch(request: Request): Promise<Response> {
    const denied = () => new Response(null, { status: 429 });
    try {
      if (
        request.method !== "POST" ||
        new URL(request.url).pathname !== "/reserve"
      )
        return denied();
      const limits = configuredLimits(this.env);
      if (!limits) return denied();
      const raw = await request.text();
      if (raw.length > 1024) return denied();
      const data = JSON.parse(raw) as Record<string, unknown>;
      const {
        actorId,
        requestId,
        day,
        providerId: route,
        inputBytes,
        maxOutputTokens,
      } = data;
      const charges = routes.get(route as string);
      if (
        !charges ||
        Object.keys(data).length !== 6 ||
        typeof actorId !== "string" ||
        !uuidV4.test(actorId) ||
        typeof requestId !== "string" ||
        !uuidV4.test(requestId) ||
        day !== utcDay() ||
        !validInteger(inputBytes, charges.inputBytes) ||
        maxOutputTokens !== charges.outputTokens
      )
        return denied();
      const charge: Usage = {
        requests: 1,
        inputBytes: inputBytes as number,
        outputTokens: maxOutputTokens as number,
      };
      const accepted = await this.storage.transaction(async (txn) => {
        if (day !== utcDay()) return false;
        const requestKey = "request:" + requestId.toLowerCase();
        if ((await txn.get(requestKey)) !== undefined) return false;
        const actorKey = "actor:" + actorId.toLowerCase();
        const global = add(
          (await txn.get<Usage>("global")) ?? zero(),
          charge,
          limits.global,
        );
        const actor = add(
          (await txn.get<Usage>(actorKey)) ?? zero(),
          charge,
          limits.actor,
        );
        if (!global || !actor) return false;
        await txn.put("global", global);
        await txn.put(actorKey, actor);
        await txn.put(requestKey, true);
        return true;
      });
      if (!accepted) return denied();
      // A failed alarm setup denies the provider call; reservation stays consumed.
      // Requests carrying old day headers are never accepted after midnight.
      await this.storage.setAlarm(
        Date.parse((day as string) + "T00:00:00Z") + 2 * 86_400_000,
      );
      return new Response(null, { status: 204 });
    } catch {
      return new Response(null, { status: 503 });
    }
  }
  async alarm() {
    await this.storage.deleteAll();
  }
}
