import { GEMINI, HAIKU, SONNET, SPEECH_FLASH, SPEECH_TURBO, type PlanConfig } from "./config";
import type { Area, PlanId, SolverRoute, UsageStep } from "./types";

export const HAIKU_REASONING_BUDGET = 2000;

/** Models OpenRouter refuses to run with reasoning disabled. */
export const REASONING_MANDATORY = new Set<string>([GEMINI, SONNET]);

export interface Choice {
  model: string;
  reasoningBudget: number | null;
}

const AREAS = new Set<Area>(["math", "physicsChemistry", "biologyGeology", "reading", "other"]);

export function parseArea(value: string | undefined): Area | null {
  if (!value || !AREAS.has(value as Area)) return null;
  return value as Area;
}

const STEPS = new Set(["explain", "hint", "attempt", "solution", "other"]);

/** X-LearnLayer-Step: which part of the lesson asked (explain a formula, a hint, check an attempt, the full solution). */
export function parseStep(value: string | undefined): UsageStep | null {
  const step = value?.trim().toLowerCase();
  return step && STEPS.has(step) ? (step as UsageStep) : null;
}

export function parseRoute(value: string | undefined): SolverRoute | null {
  if (value === "fast" || value === "strong") return value;
  return null;
}

/**
 * The Mac app's `ModelRouting.cheapFirstChoice` (config B), on every plan: never Sonnet first.
 * Gemini reads every question sent with a page image and answers physics, chemistry, biology
 * and reading; maths, and a question whose subject is unknown, go to Haiku with thinking.
 * Sonnet stays reachable on paid plans when the app asks for it by name (no routing headers),
 * as "Explain better" and an escalated answer do.
 */
export function choice(route: SolverRoute, area: Area, hasFigure: boolean, plan: PlanId): Choice {
  void route;
  void plan;
  const haikuThink: Choice = { model: HAIKU, reasoningBudget: HAIKU_REASONING_BUDGET };
  const geminiChoice: Choice = { model: GEMINI, reasoningBudget: null };
  if (hasFigure) return geminiChoice;
  switch (area) {
    case "math":
    case "other":
      return haikuThink;
    case "physicsChemistry":
    case "biologyGeology":
    case "reading":
      return geminiChoice;
  }
}

export interface EnforceInput {
  requested: string;
  plan: PlanConfig;
  purpose: "chat" | "speech";
  area: Area | null;
  route: SolverRoute | null;
  hasFigure: boolean;
}

/** Server-side model. A client on the free plan cannot keep Sonnet or an unknown id. */
export function enforceModel(input: EnforceInput): Choice {
  if (input.purpose === "speech") {
    const allowed = input.plan.speechModels;
    if (allowed.includes(input.requested)) return { model: input.requested, reasoningBudget: null };
    const fallback = input.plan.id === "free" ? SPEECH_FLASH : SPEECH_TURBO;
    return { model: allowed.includes(fallback) ? fallback : allowed[0], reasoningBudget: null };
  }
  if (input.area && input.route) {
    return choice(input.route, input.area, input.hasFigure, input.plan.id);
  }
  if (input.plan.chatModels.includes(input.requested)) {
    return {
      model: input.requested,
      reasoningBudget: input.requested === HAIKU ? HAIKU_REASONING_BUDGET : null,
    };
  }
  return choice("strong", "other", false, input.plan.id);
}

export function applyModel(body: Record<string, unknown>, choice: Choice): void {
  body.model = choice.model;
  const maxTokens = typeof body.max_tokens === "number" ? body.max_tokens : 4000;
  const capped = Math.min(Math.max(maxTokens, 1), 16000);
  body.max_tokens = capped;
  if (choice.reasoningBudget && choice.reasoningBudget > 0) {
    body.reasoning = { max_tokens: Math.min(choice.reasoningBudget, Math.floor(capped / 2)) };
  } else if (REASONING_MANDATORY.has(choice.model)) {
    // OpenRouter answers 400 "Reasoning is mandatory" when these are asked not to think.
    // Keep thinking small and leave the answer most of the budget.
    const budget = Math.max(1024, Math.min(4000, Math.floor(capped / 4)));
    body.max_tokens = Math.max(capped, budget + 1024);
    body.reasoning = { max_tokens: budget };
  } else {
    body.reasoning = { enabled: false };
  }
}
