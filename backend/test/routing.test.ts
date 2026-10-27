import { describe, expect, it } from "vitest";
import { GEMINI, HAIKU, SONNET, SPEECH_FLASH, SPEECH_TURBO, loadConfig } from "../src/config";
import { HAIKU_REASONING_BUDGET, choice, enforceModel } from "../src/routing";
import type { Area, Env, SolverRoute } from "../src/types";

const areas: Area[] = ["math", "physicsChemistry", "biologyGeology", "reading", "other"];
const routes: SolverRoute[] = ["fast", "strong"];
const config = loadConfig({} as Env);

describe("model routing", () => {
  it("matches the paid plan table from the Mac app", () => {
    expect(choice("strong", "math", false, "paid")).toEqual({ model: SONNET, reasoningBudget: null });
    expect(choice("strong", "physicsChemistry", false, "paid")).toEqual({ model: GEMINI, reasoningBudget: null });
    expect(choice("strong", "biologyGeology", false, "paid")).toEqual({ model: GEMINI, reasoningBudget: null });
    expect(choice("fast", "reading", false, "paid")).toEqual({ model: GEMINI, reasoningBudget: null });
    expect(choice("strong", "math", true, "paid")).toEqual({ model: SONNET, reasoningBudget: null });
    expect(choice("strong", "physicsChemistry", true, "paid")).toEqual({ model: GEMINI, reasoningBudget: null });
    expect(choice("strong", "other", false, "paid")).toEqual({ model: SONNET, reasoningBudget: null });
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
      plan: config.plans.paid,
      purpose: "chat",
      area: null,
      route: null,
      hasFigure: false,
    });
    expect(enforced.model).toBe(GEMINI);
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

  it("prices the paid plan at €20 and leaves the year unset", () => {
    expect(config.plans.paid.monthlyPriceCents).toBe(2000);
    expect(config.plans.paid.yearlyPriceCents).toBeNull();
    expect(config.plans.free.dailyRequestLimit).toBeLessThanOrEqual(config.plans.free.monthlyRequestLimit);
  });
});
