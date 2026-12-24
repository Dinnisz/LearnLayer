import type { Env, PlanId } from "./types";

export type Currency = "EUR" | "USD" | "GBP";

export interface PlanPrices {
  month: number;
  year: number | null;
}

export interface PlanConfig {
  id: PlanId;
  name: string;
  /** @deprecated Prefer `prices`. Kept so older callers still compile during the cutover. */
  monthlyPriceCents: number;
  yearlyPriceCents: number | null;
  currency: Currency;
  prices: Record<Currency, PlanPrices>;
  /** Abuse backstop only — not shown in the product UI. */
  dailyRequestBackstop: number;
  dailyCostLimitUsdMicros: number;
  /** A quarter of the month, fixed: unused credits do not carry over. Null = no weekly window. */
  weeklyCostLimitUsdMicros: number | null;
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
  authIpPerHour: number;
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
/** The tutor's voices since 2026-12-11 (app/core/voice/tutorVoices.ts): about a third of Flash's price, every plan. */
export const SPEECH_GEMINI = "google/gemini-3.8-flash-tts";
/** Kokoro 82M (hexgrad) on OpenRouter: the cheapest voice, about $1 a million characters. */
export const SPEECH_KOKORO = "hexgrad/kokoro-82m";

function num(value: string | undefined, fallback: number): number {
  if (value == null || value.trim() === "") return fallback;
  const parsed = Number(value);
  return Number.isFinite(parsed) ? parsed : fallback;
}

function optionalNum(value: string | undefined): number | null {
  if (value == null || value.trim() === "") return null;
  const parsed = Number(value);
  return Number.isFinite(parsed) && parsed > 0 ? Math.round(parsed) : null;
}

function optionalCents(value: string | undefined): number | null {
  if (value == null || value.trim() === "") return null;
  const parsed = Number(value);
  return Number.isFinite(parsed) && parsed > 0 ? Math.round(parsed) : null;
}

/** Eurozone ISO country codes (cf-ipcountry). */
export const EUROZONE = new Set([
  "AT", "BE", "HR", "CY", "EE", "FI", "FR", "DE", "GR", "IE", "IT", "LV", "LT", "LU", "MT", "NL", "PT", "SK", "SI", "ES",
]);

/** The UK and the Crown Dependencies, which Paddle charges in pounds with VAT included. */
export const POUND_AREA = new Set(["GB", "GG", "JE", "IM"]);

/** Taxes are inside the price in euros and pounds, and added at checkout in dollars. */
export function taxIncludedIn(currency: Currency): boolean {
  return currency !== "USD";
}

/** `gbp` is false until the pound prices exist in Paddle; until then the UK pays in dollars like everyone else. */
export function currencyForCountry(country: string | null | undefined, options: { gbp?: boolean } = {}): Currency {
  const code = country?.toUpperCase();
  if (code && EUROZONE.has(code)) return "EUR";
  if (code && options.gbp && POUND_AREA.has(code)) return "GBP";
  return "USD";
}

/** 1 credit = $0.01 of API cost. */
const CREDIT_MICROS = 10_000;

/**
 * The week holds a quarter of the month, rounded up to a whole credit. It is a fixed cap that resets every Monday at
 * 00:00 UTC: what a student leaves unused is lost, never carried into the next week.
 */
export function weeklyShare(monthlyMicros: number): number {
  return Math.ceil(monthlyMicros / 4 / CREDIT_MICROS) * CREDIT_MICROS;
}

/**
 * The share of the week one UTC day may use: enough for a heavy study day, but a student cannot spend the whole week
 * in one sitting (Pro 160 of 400, Plus 70 of 175, Free 3 of 8). Change `DAILY_SHARE_OF_WEEK` to move it.
 */
export const DAILY_SHARE_OF_WEEK = 0.4;

export function dailyShare(weeklyMicros: number, share = DAILY_SHARE_OF_WEEK): number {
  return Math.max(CREDIT_MICROS, Math.round((weeklyMicros * share) / CREDIT_MICROS) * CREDIT_MICROS);
}

/** Defaults match `PlanDefaults` in the Mac app. Prices are config, not literals in the routes. */
export function loadConfig(env: Env): AppConfig {
  const plusMonth = num(env.PAID_MONTHLY_CENTS, 2300);
  const plusYear = optionalCents(env.PAID_YEARLY_CENTS ?? "23000");
  const proMonth = num(env.PRO_MONTHLY_CENTS, 5000);
  const proYear = optionalCents(env.PRO_YEARLY_CENTS ?? "48000");
  const plusUsdMonth = num(env.PAID_USD_MONTHLY_CENTS, plusMonth);
  // An empty PAID_YEARLY_CENTS closes yearly checkout in both currencies unless USD is set explicitly.
  const plusUsdYear =
    env.PAID_USD_YEARLY_CENTS != null
      ? optionalCents(env.PAID_USD_YEARLY_CENTS)
      : plusYear;
  const proUsdMonth = num(env.PRO_USD_MONTHLY_CENTS, proMonth);
  const proUsdYear =
    env.PRO_USD_YEARLY_CENTS != null ? optionalCents(env.PRO_USD_YEARLY_CENTS) : proYear;
  // Pound prices include VAT, like the euro ones. Round prices, not a conversion: see wrangler.toml.
  const plusGbpMonth = num(env.PAID_GBP_MONTHLY_CENTS, 1999);
  const plusGbpYear = optionalCents(env.PAID_GBP_YEARLY_CENTS ?? "19900");
  const proGbpMonth = num(env.PRO_GBP_MONTHLY_CENTS, 4499);
  const proGbpYear = optionalCents(env.PRO_GBP_YEARLY_CENTS ?? "44900");

  // Only the month is set per plan. The week is a quarter of it and the day a share of the week, unless a variable
  // pins them (FREE_/PAID_/PRO_WEEKLY_COST_MICROS, *_DAILY_COST_MICROS, DAILY_SHARE_OF_WEEK).
  const share = num(env.DAILY_SHARE_OF_WEEK, DAILY_SHARE_OF_WEEK);
  const windows = (monthly: number, weekly: string | undefined, daily: string | undefined) => {
    const week = optionalNum(weekly) ?? weeklyShare(monthly);
    return { monthly, weekly: week, daily: num(daily, dailyShare(week, share)) };
  };
  const free = windows(num(env.FREE_MONTHLY_COST_MICROS, 300_000), env.FREE_WEEKLY_COST_MICROS, env.FREE_DAILY_COST_MICROS);
  const plus = windows(num(env.PAID_MONTHLY_COST_MICROS, 7_000_000), env.PAID_WEEKLY_COST_MICROS, env.PAID_DAILY_COST_MICROS);
  const pro = windows(num(env.PRO_MONTHLY_COST_MICROS, 16_000_000), env.PRO_WEEKLY_COST_MICROS, env.PRO_DAILY_COST_MICROS);

  return {
    plans: {
      free: {
        id: "free",
        name: "Free",
        monthlyPriceCents: 0,
        yearlyPriceCents: 0,
        currency: "EUR",
        prices: { EUR: { month: 0, year: 0 }, USD: { month: 0, year: 0 }, GBP: { month: 0, year: 0 } },
        dailyRequestBackstop: num(env.FREE_DAILY_REQUEST_BACKSTOP, 300),
        dailyCostLimitUsdMicros: free.daily,
        weeklyCostLimitUsdMicros: free.weekly,
        monthlyCostLimitUsdMicros: free.monthly,
        chatModels: [HAIKU, GEMINI, DEEPSEEK],
        speechModels: [SPEECH_GEMINI, SPEECH_KOKORO, SPEECH_FLASH],
      },
      plus: {
        id: "plus",
        name: "Plus",
        monthlyPriceCents: plusMonth,
        yearlyPriceCents: plusYear,
        currency: "EUR",
        prices: {
          EUR: { month: plusMonth, year: plusYear },
          USD: { month: plusUsdMonth, year: plusUsdYear },
          GBP: { month: plusGbpMonth, year: plusGbpYear },
        },
        dailyRequestBackstop: num(env.PAID_DAILY_REQUEST_BACKSTOP, 2000),
        dailyCostLimitUsdMicros: plus.daily,
        weeklyCostLimitUsdMicros: plus.weekly,
        monthlyCostLimitUsdMicros: plus.monthly,
        chatModels: [HAIKU, GEMINI, DEEPSEEK, SONNET],
        speechModels: [SPEECH_GEMINI, SPEECH_KOKORO, SPEECH_TURBO, SPEECH_FLASH],
      },
      pro: {
        id: "pro",
        name: "Pro",
        monthlyPriceCents: proMonth,
        yearlyPriceCents: proYear,
        currency: "EUR",
        prices: {
          EUR: { month: proMonth, year: proYear },
          USD: { month: proUsdMonth, year: proUsdYear },
          GBP: { month: proGbpMonth, year: proGbpYear },
        },
        dailyRequestBackstop: num(env.PRO_DAILY_REQUEST_BACKSTOP, 2000),
        dailyCostLimitUsdMicros: pro.daily,
        weeklyCostLimitUsdMicros: pro.weekly,
        monthlyCostLimitUsdMicros: pro.monthly,
        chatModels: [HAIKU, GEMINI, DEEPSEEK, SONNET],
        speechModels: [SPEECH_GEMINI, SPEECH_KOKORO, SPEECH_TURBO, SPEECH_FLASH],
      },
    },
    spendKillMicros: num(env.SPEND_KILL_MICROS, 150_000_000),
    spendKillSwitch: env.SPEND_KILL_SWITCH === "1" || env.SPEND_KILL_SWITCH === "true",
    rateUserPerMinute: num(env.RATE_USER_PER_MINUTE, 30),
    rateIpPerMinute: num(env.RATE_IP_PER_MINUTE, 90),
    authPerHour: num(env.AUTH_PER_HOUR, 8),
    // Per IP, not per address: a school or a family shares one address, so this is far looser than authPerHour.
    authIpPerHour: num(env.AUTH_IP_PER_HOUR, 60),
    accessTtlSeconds: 15 * 60,
    refreshTtlSeconds: 30 * 24 * 60 * 60,
    codeTtlSeconds: 10 * 60,
    codeMaxAttempts: 5,
    resendGapMs: 30_000,
  };
}
