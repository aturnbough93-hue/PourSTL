export const LIMITS: Readonly<{
  questionCharacters: number;
  questionBytes: number;
  answerCharacters: number;
  answerBytes: number;
  outputTokens: number;
  maxTimeoutMs: number;
}>;
type ProviderResult =
  { status: "ok"; text: string } | { status: "unavailable" | "denied" };
type Provider = {
  id: string;
  call(input: {
    system: string;
    question: string;
    maxOutputTokens: number;
    signal: AbortSignal;
  }): Promise<ProviderResult>;
};
export function createBartenderInference<Context>(config: {
  authorize(
    context: Context,
    options: { signal: AbortSignal },
  ): Promise<boolean> | boolean;
  reserve(
    context: Context,
    options: {
      providerId: string;
      maxOutputTokens: number;
      inputBytes: number;
      signal: AbortSignal;
    },
  ): Promise<boolean> | boolean;
  primary: Provider;
  fallback?: Provider;
  allowFallback?: boolean;
  timeoutMs?: number;
}): (
  input: unknown,
  context: Context,
) => Promise<
  | { ok: true; answer: string; source: "omniagent" }
  | { ok: false; code: string }
>;
