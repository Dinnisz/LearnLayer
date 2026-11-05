import type { Env, PlanId } from "./types";

export interface PlanConfig {
  id: PlanId;
  name: string;
  monthlyPriceCents: number;
  /** Null until a yearly price is set. Checkout for the year stays closed. */
  yearlyPriceCents: number | null;
  currency: "EUR";
  dailyRequestLimit: number;
  monthlyRequestLimit: number;
  monthlyCostLimitUsdMicros: number;
  chatModels: string[];
  speechModels: string[];
}

export interface AppConfig {
  plans: Record<PlanId, PlanConfig>;
  spendKillMicros: number;
  spendKillSwitch: boolean;
  rateUserPerMinute: number;
  rateIpPerMinute: number;
  authPerHour: number;
  accessTtlSeconds: number;
  refreshTtlSeconds: number;
  codeTtlSeconds: number;
  codeMaxAttempts: number;
  resendGapMs: number;
}

export const HAIKU = "anthropic/claude-haiku-5.5";
export const SONNET = "anthropic/claude-sonnet-5.5";
export const GEMINI = "google/gemini-3.8-flash";
/** The mascot's lesson («Explica-me»): the app asks it by name, with Sonnet as its own fallback. */
export const DEEPSEEK = "deepseek/deepseek-v4.1-flash";
export const SPEECH_TURBO = "elevenlabs/eleven-v4-turbo";
export const SPEECH_FLASH = "elevenlabs/eleven-flash-v2.5";

function num(value: string | undefined, fallback: number): number {
  if (value == null || value.trim() === "") return fallback;
  const parsed = Number(value);
  return Number.isFinite(parsed) ? parsed : fallback;
}

function optionalCents(value: string | undefined): number | null {
  if (value == null || value.trim() === "") return null;
  const parsed = Number(value);
  return Number.isFinite(parsed) && parsed > 0 ? Math.round(parsed) : null;
}

/** Defaults match `PlanDefaults` in the Mac app. Prices are config, not literals in the routes. */
export function loadConfig(env: Env): AppConfig {
  const paidMonthly = num(env.PAID_MONTHLY_CENTS, 2000);
  return {
    plans: {
      free: {
        id: "free",
        name: "Free",
        monthlyPriceCents: 0,
        yearlyPriceCents: 0,
        currency: "EUR",
        dailyRequestLimit: num(env.FREE_DAILY_REQUESTS, 8),
        monthlyRequestLimit: num(env.FREE_MONTHLY_REQUESTS, 30),
        monthlyCostLimitUsdMicros: num(env.FREE_MONTHLY_COST_MICROS, 400_000),
        chatModels: [HAIKU, GEMINI, DEEPSEEK],
        speechModels: [SPEECH_FLASH],
      },
      plus: {
        id: "plus",
        name: "Plus",
        monthlyPriceCents: paidMonthly,
        yearlyPriceCents: optionalCents(env.PAID_YEARLY_CENTS ?? "19000"),
        currency: "EUR",
        dailyRequestLimit: num(env.PAID_DAILY_REQUESTS, 35),
        monthlyRequestLimit: num(env.PAID_MONTHLY_REQUESTS, 350),
        monthlyCostLimitUsdMicros: num(env.PAID_MONTHLY_COST_MICROS, 8_000_000),
        chatModels: [HAIKU, GEMINI, DEEPSEEK, SONNET],
        speechModels: [SPEECH_TURBO, SPEECH_FLASH],
      },
      pro: {
        id: "pro",
        name: "Pro",
        monthlyPriceCents: num(env.PRO_MONTHLY_CENTS, 5000),
        yearlyPriceCents: optionalCents(env.PRO_YEARLY_CENTS ?? "48000"),
        currency: "EUR",
        dailyRequestLimit: num(env.PRO_DAILY_REQUESTS, 100),
        monthlyRequestLimit: num(env.PRO_MONTHLY_REQUESTS, 1000),
        monthlyCostLimitUsdMicros: num(env.PRO_MONTHLY_COST_MICROS, 20_000_000),
        chatModels: [HAIKU, GEMINI, DEEPSEEK, SONNET],
        speechModels: [SPEECH_TURBO, SPEECH_FLASH],
      },
    },
    spendKillMicros: num(env.SPEND_KILL_MICROS, 50_000_000),
    spendKillSwitch: env.SPEND_KILL_SWITCH === "1" || env.SPEND_KILL_SWITCH === "true",
    rateUserPerMinute: num(env.RATE_USER_PER_MINUTE, 30),
    rateIpPerMinute: num(env.RATE_IP_PER_MINUTE, 90),
    authPerHour: num(env.AUTH_PER_HOUR, 8),
    accessTtlSeconds: 15 * 60,
    refreshTtlSeconds: 30 * 24 * 60 * 60,
    codeTtlSeconds: 10 * 60,
    codeMaxAttempts: 5,
    resendGapMs: 30_000,
  };
}
