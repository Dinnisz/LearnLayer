/** USD micros (1 USD = 1_000_000). Enough to reserve before OpenRouter reports the real cost. */
export function estimateChatMicros(model: string): number {
  const id = model.toLowerCase();
  if (id.includes("sonnet")) return 40_000;
  if (id.includes("gemini")) return 20_000;
  if (id.includes("haiku")) return 3_000;
  if (id.includes("deepseek")) return 15_000;
  return 40_000;
}

/**
 * The audio response carries no reported cost, so this estimate is what a line costs the student.
 * ElevenLabs on OpenRouter: turbo/flash are $20 / million characters, others $40. Gemini TTS is billed by audio
 * tokens ($9 / million, about 25 a second): measured 2026-12-11 at about 14.6 micros a character (270 characters,
 * 17.5 s), counted as 16. Kokoro 82M is $0.99 / million characters at DeepInfra ($4 at Together), counted as 1.
 */
export function estimateSpeechMicros(model: string, characters: number): number {
  const id = model.toLowerCase();
  const billed = Math.min(characters, 10_000);
  if (id.includes("kokoro")) return Math.max(1, billed);
  if (id.includes("gemini")) return Math.max(1, billed * 16);
  const microsPerChar = id.includes("flash") || id.includes("turbo") ? 20 : 40;
  return Math.max(1, billed * microsPerChar);
}

export interface ReportedUsage {
  promptTokens: number;
  completionTokens: number;
  costUsdMicros: number | null;
  /** Prompt tokens served from the provider's prompt cache (usage.prompt_tokens_details.cached_tokens). */
  cachedTokens?: number;
}

export function usageFromJson(value: unknown): ReportedUsage | null {
  if (!value || typeof value !== "object") return null;
  const usage = value as Record<string, unknown>;
  const prompt = numberField(usage.prompt_tokens);
  const completion = numberField(usage.completion_tokens);
  const cost = numberField(usage.cost);
  if (prompt == null && completion == null && cost == null) return null;
  const details = usage.prompt_tokens_details;
  const cached = details && typeof details === "object" ? numberField((details as Record<string, unknown>).cached_tokens) : null;
  return {
    promptTokens: prompt ?? 0,
    completionTokens: completion ?? 0,
    costUsdMicros: cost == null ? null : Math.max(0, Math.round(cost * 1_000_000)),
    cachedTokens: cached ?? 0,
  };
}

function numberField(value: unknown): number | null {
  return typeof value === "number" && Number.isFinite(value) ? value : null;
}

/** Pulls the last usage object out of an OpenRouter SSE body. */
export function usageFromSSE(text: string): ReportedUsage | null {
  let found: ReportedUsage | null = null;
  for (const line of text.split("\n")) {
    const trimmed = line.trim();
    if (!trimmed.startsWith("data:")) continue;
    const payload = trimmed.slice(5).trim();
    if (payload === "[DONE]") continue;
    try {
      const json = JSON.parse(payload) as { usage?: unknown };
      const usage = usageFromJson(json.usage);
      if (usage) found = usage;
    } catch {
      // Incomplete or non-JSON keepalive lines are ignored.
    }
  }
  return found;
}

/** USD per million input tokens, rounded up: the floor of what a request costs once the provider has read it. */
const INPUT_PRICE_MICROS_PER_TOKEN: Array<[string, number]> = [
  ["sonnet", 3],
  ["haiku", 1],
  ["gemini", 0.5],
  ["deepseek", 0.5],
];

/**
 * What the input alone costs, at about 3 bytes of request body per token (images travel as base64, which this
 * over-counts, so the floor stays on the safe side). Used when a cancelled stream's real cost never arrives.
 */
export function inputFloorMicros(model: string, bodyBytes: number): number {
  const id = model.toLowerCase();
  const perToken = INPUT_PRICE_MICROS_PER_TOKEN.find(([key]) => id.includes(key))?.[1] ?? 3;
  return Math.ceil((Math.max(0, bodyBytes) / 3) * perToken);
}
