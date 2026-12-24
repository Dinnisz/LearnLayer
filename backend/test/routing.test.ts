import { planForPrice, priceFor } from "../src/paddle";
import { describe, expect, it } from "vitest";
import { DEEPSEEK, GEMINI, HAIKU, SONNET, SPEECH_FLASH, SPEECH_GEMINI, SPEECH_KOKORO, SPEECH_TURBO, loadConfig, weeklyShare, dailyShare } from "../src/config";
import { HAIKU_REASONING_BUDGET, choice, enforceModel } from "../src/routing";
import { estimateSpeechMicros } from "../src/pricing";
import type { Area, Env, SolverRoute } from "../src/types";

const areas: Area[] = ["math", "physicsChemistry", "biologyGeology", "reading", "other"];
const routes: SolverRoute[] = ["fast", "strong"];
const config = loadConfig({} as Env);

describe("model routing", () => {
  it("routes cheap first on every plan, like the Mac app's config B", () => {
    const haikuThink = { model: HAIKU, reasoningBudget: HAIKU_REASONING_BUDGET };
    const gemini = { model: GEMINI, reasoningBudget: null };
    for (const plan of ["free", "plus", "pro"] as const) {
      for (const route of routes) {
        expect(choice(route, "math", false, plan)).toEqual(haikuThink);
        expect(choice(route, "other", false, plan)).toEqual(haikuThink);
        expect(choice(route, "physicsChemistry", false, plan)).toEqual(gemini);
        expect(choice(route, "biologyGeology", false, plan)).toEqual(gemini);
        expect(choice(route, "reading", false, plan)).toEqual(gemini);
        for (const area of areas) expect(choice(route, area, true, plan)).toEqual(gemini);
      }
    }
  });

  it("keeps a paid client's explicit Sonnet request when no routing headers are sent", () => {
    const enforced = enforceModel({ requested: SONNET, plan: config.plans.plus, purpose: "chat", area: null, route: null, hasFigure: false });
    expect(enforced).toEqual({ model: SONNET, reasoningBudget: null });
  });

  it("keeps Sonnet off the free plan, including the app's other+strong case", () => {
    for (const area of areas) {
      for (const route of routes) {
        for (const hasFigure of [false, true]) {
          const picked = choice(route, area, hasFigure, "free");
          expect(picked.model).not.toBe(SONNET);
          expect(picked.reasoningBudget).toBe(picked.model === HAIKU ? HAIKU_REASONING_BUDGET : null);
        }
      }
    }
    expect(choice("strong", "math", false, "free").model).toBe(HAIKU);
    expect(choice("strong", "other", false, "free").model).toBe(HAIKU);
    expect(choice("strong", "math", true, "free").model).toBe(GEMINI);
  });

  it("rewrites a free client that asks for Sonnet", () => {
    const enforced = enforceModel({
      requested: SONNET,
      plan: config.plans.free,
      purpose: "chat",
      area: "math",
      route: "strong",
      hasFigure: false,
    });
    expect(enforced.model).toBe(HAIKU);
  });

  it("keeps an allowed paid model when the client omits routing headers", () => {
    const enforced = enforceModel({
      requested: GEMINI,
      plan: config.plans.plus,
      purpose: "chat",
      area: null,
      route: null,
      hasFigure: false,
    });
    expect(enforced.model).toBe(GEMINI);
  });

  it("keeps the lesson's DeepSeek on every plan instead of rewriting it to Sonnet", () => {
    for (const plan of [config.plans.free, config.plans.plus, config.plans.pro]) {
      const enforced = enforceModel({ requested: DEEPSEEK, plan, purpose: "chat", area: null, route: null, hasFigure: false });
      expect(enforced).toEqual({ model: DEEPSEEK, reasoningBudget: null });
    }
  });

  it("downgrades free speech to Flash", () => {
    const enforced = enforceModel({
      requested: SPEECH_TURBO,
      plan: config.plans.free,
      purpose: "speech",
      area: null,
      route: null,
      hasFigure: false,
    });
    expect(enforced.model).toBe(SPEECH_FLASH);
  });

  it("keeps the tutor's Gemini and Kokoro voices on every plan", () => {
    for (const plan of [config.plans.free, config.plans.plus, config.plans.pro]) {
      for (const requested of [SPEECH_GEMINI, SPEECH_KOKORO]) {
        const enforced = enforceModel({ requested, plan, purpose: "speech", area: null, route: null, hasFigure: false });
        expect(enforced.model).toBe(requested);
      }
    }
  });

  it("counts a spoken line at what its voice costs", () => {
    expect(estimateSpeechMicros(SPEECH_KOKORO, 1000)).toBe(1000);
    expect(estimateSpeechMicros(SPEECH_GEMINI, 1000)).toBe(16_000);
    expect(estimateSpeechMicros(SPEECH_FLASH, 1000)).toBe(20_000);
    expect(estimateSpeechMicros(SPEECH_KOKORO, 50_000)).toBe(10_000);
  });

  it("prices Free, Plus and Pro with their credit cost windows", () => {
    expect(config.plans.free.monthlyCostLimitUsdMicros).toBe(300_000);
    expect(config.plans.free.weeklyCostLimitUsdMicros).toBe(80_000);
    expect(config.plans.free.dailyCostLimitUsdMicros).toBe(30_000);
    expect(config.plans.plus.monthlyPriceCents).toBe(2300);
    expect(config.plans.plus.yearlyPriceCents).toBe(23000);
    expect(config.plans.plus.monthlyCostLimitUsdMicros).toBe(7_000_000);
    expect(config.plans.plus.weeklyCostLimitUsdMicros).toBe(1_750_000);
    expect(config.plans.plus.dailyCostLimitUsdMicros).toBe(700_000);
    expect(config.plans.pro.monthlyPriceCents).toBe(5000);
    expect(config.plans.pro.yearlyPriceCents).toBe(48000);
    expect(config.plans.pro.monthlyCostLimitUsdMicros).toBe(16_000_000);
    expect(config.plans.pro.weeklyCostLimitUsdMicros).toBe(4_000_000);
    expect(config.plans.pro.dailyCostLimitUsdMicros).toBe(1_600_000);
    expect(config.plans.plus.prices.EUR.year).toBe(23000);
    expect(config.plans.plus.prices.USD.year).toBe(23000);
    expect(config.plans.plus.prices.USD.month).toBe(2300);
  });

  it("keeps the week a fixed quarter of the month and the day a share of the week", () => {
    expect(weeklyShare(16_000_000)).toBe(4_000_000);
    expect(weeklyShare(7_000_000)).toBe(1_750_000);
    expect(weeklyShare(300_000)).toBe(80_000);
    expect(dailyShare(4_000_000)).toBe(1_600_000);
    expect(dailyShare(1_750_000)).toBe(700_000);
    expect(dailyShare(4_000_000, 0.5)).toBe(2_000_000);
    const pinned = loadConfig({ PRO_WEEKLY_COST_MICROS: "5000000", PRO_DAILY_COST_MICROS: "900000" } as never);
    expect(pinned.plans.pro.weeklyCostLimitUsdMicros).toBe(5_000_000);
    expect(pinned.plans.pro.dailyCostLimitUsdMicros).toBe(900_000);
    const share = loadConfig({ DAILY_SHARE_OF_WEEK: "0.5" } as never);
    expect(share.plans.pro.dailyCostLimitUsdMicros).toBe(2_000_000);
  });

  it("maps Paddle price ids to the plan they buy", () => {
    const env = {
      PADDLE_PRICE_MONTHLY: "pri_plus_m",
      PADDLE_PRICE_YEARLY: "pri_plus_y",
      PADDLE_PRICE_PRO_MONTHLY: "pri_pro_m",
      PADDLE_PRICE_PRO_YEARLY: "pri_pro_y",
      PADDLE_PRICE_USD_MONTHLY: "pri_plus_m_usd",
      PADDLE_PRICE_USD_YEARLY: "pri_plus_y_usd",
      PADDLE_PRICE_USD_PRO_MONTHLY: "pri_pro_m_usd",
      PADDLE_PRICE_USD_PRO_YEARLY: "pri_pro_y_usd",
    } as Env;
    expect(planForPrice(env, "pri_plus_m")).toBe("plus");
    expect(planForPrice(env, "pri_plus_y")).toBe("plus");
    expect(planForPrice(env, "pri_plus_m_usd")).toBe("plus");
    expect(planForPrice(env, "pri_plus_y_usd")).toBe("plus");
    expect(planForPrice(env, "pri_pro_m")).toBe("pro");
    expect(planForPrice(env, "pri_pro_y")).toBe("pro");
    expect(planForPrice(env, "pri_pro_m_usd")).toBe("pro");
    expect(planForPrice(env, "pri_pro_y_usd")).toBe("pro");
    expect(planForPrice(env, "pri_other")).toBeNull();
    expect(priceFor(env, "pro", "year")).toBe("pri_pro_y");
    expect(priceFor(env, "plus", "month")).toBe("pri_plus_m");
    expect(priceFor(env, "pro", "year", "USD")).toBe("pri_pro_y_usd");
    expect(priceFor(env, "plus", "month", "USD")).toBe("pri_plus_m_usd");
    expect(priceFor(env, "plus", "year", "EUR")).toBe("pri_plus_y");
  });

  it("charges the UK in pounds only once the four pound prices exist", async () => {
    const { currencyForCountry, taxIncludedIn } = await import("../src/config");
    const { gbpPriced } = await import("../src/paddle");
    const gbp = {
      PADDLE_PRICE_GBP_MONTHLY: "pri_plus_m_gbp",
      PADDLE_PRICE_GBP_YEARLY: "pri_plus_y_gbp",
      PADDLE_PRICE_GBP_PRO_MONTHLY: "pri_pro_m_gbp",
      PADDLE_PRICE_GBP_PRO_YEARLY: "pri_pro_y_gbp",
    } as Env;
    expect(gbpPriced(gbp)).toBe(true);
    expect(gbpPriced({ ...gbp, PADDLE_PRICE_GBP_PRO_YEARLY: "" } as Env)).toBe(false);
    expect(currencyForCountry("GB", { gbp: true })).toBe("GBP");
    expect(currencyForCountry("je", { gbp: true })).toBe("GBP");
    expect(currencyForCountry("GB")).toBe("USD");
    expect(currencyForCountry("PT", { gbp: true })).toBe("EUR");
    expect(currencyForCountry("US", { gbp: true })).toBe("USD");
    expect(priceFor(gbp, "plus", "month", "GBP")).toBe("pri_plus_m_gbp");
    expect(priceFor(gbp, "pro", "year", "GBP")).toBe("pri_pro_y_gbp");
    expect(planForPrice(gbp, "pri_plus_y_gbp")).toBe("plus");
    expect(planForPrice(gbp, "pri_pro_m_gbp")).toBe("pro");
    expect(taxIncludedIn("GBP")).toBe(true);
    expect(taxIncludedIn("EUR")).toBe(true);
    expect(taxIncludedIn("USD")).toBe(false);
  });
});

describe("applyModel reasoning", () => {
  it("never disables reasoning on models where OpenRouter makes it mandatory", async () => {
    const { applyModel } = await import("../src/routing");
    for (const model of [GEMINI, SONNET]) {
      const body: Record<string, unknown> = { max_tokens: 800 };
      applyModel(body, { model, reasoningBudget: null });
      const reasoning = body.reasoning as { max_tokens?: number; enabled?: boolean };
      expect(reasoning.enabled).toBeUndefined();
      expect(reasoning.max_tokens).toBeGreaterThanOrEqual(1024);
      expect(body.max_tokens as number).toBeGreaterThan(reasoning.max_tokens!);
    }
  });
  it("still turns reasoning off where it is optional", async () => {
    const { applyModel } = await import("../src/routing");
    const body: Record<string, unknown> = {};
    applyModel(body, { model: "some/other-model", reasoningBudget: null });
    expect(body.reasoning).toEqual({ enabled: false });
  });
});
