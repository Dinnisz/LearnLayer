// Maths with no figure goes to Haiku even when its picture goes with it (Dinis, 2026-11-24): the Laplace transform of
// CDI3 2(a), whose PDF text reads «e−sπ s(s2 + 4)», went to Gemini because its picture was sent. No call is made.

import { describe, expect, it } from "vitest";
import { DiskCache, type DataFiles } from "../ai/diskCache";
import { ModelRouting } from "../ai/modelRouting";
import type { ModelOptions } from "../ai/modelClient";
import type { ProblemSolution } from "./problemSolution";
import { QuestionSession } from "./questionSession";
import { SolutionProvider, type SolverServices } from "./solutionProvider";
import type { ExamQuestion } from "./questionDetector";

function memoryFiles(): DataFiles {
  const files = new Map<string, string>();
  return {
    read: async (name) => files.get(name) ?? null,
    write: async (name, contents) => void files.set(name, contents),
  };
}

const reply = JSON.stringify({
  subject: "Matemática",
  parts: [{ label: "2(a)", asks: "a", hint: "h", steps: [], answer: { text: "f(t)", expression: null } }],
});

/** A provider whose client records the options it is made with and answers `reply`. */
function recording(routesByFigure = true) {
  const made: ModelOptions[] = [];
  const services: SolverServices = {
    solutions: new DiskCache<ProblemSolution>("solutions.json", 100, memoryFiles()),
    escalated: new DiskCache<boolean>("escalated-answers.json", 300, memoryFiles()),
    client: (options) => {
      made.push(options);
      return { complete: async () => ({ content: reply, cost: 0 }) } as never;
    },
    hasCredentials: () => true,
    config: () => "cheapFirst",
    plan: () => "paid",
    language: () => "Portuguese",
    skipsClassifierForKnownSubject: true,
    routesByFigure: () => routesByFigure,
  };
  return { provider: new SolutionProvider(services), made };
}

const picture = [new Uint8Array([0xff, 0xd8, 1, 2, 3])];
const ask = (provider: SolutionProvider, subject: string, hasFigure?: boolean) =>
  provider.solution({
    groupText: "2. (a) Determine a transformada de Laplace inversa de F(s) = e−sπ s(s2 + 4)",
    labels: ["2(a)"],
    figureNote: null,
    images: picture,
    route: "strong",
    subject,
    ...(hasFigure === undefined ? {} : { hasFigure }),
  });

describe("the first model for a question sent with its picture", () => {
  it("is Haiku with thinking for maths with no figure, the header saying no figure", async () => {
    const { provider, made } = recording();
    await ask(provider, "Matemática", false);
    expect(made[0]?.model).toBe(ModelRouting.haiku);
    expect(made[0]?.reasoningBudget).toBe(ModelRouting.haikuReasoningBudget);
    expect(made[0]?.routeArea).toBe("math");
    expect(made[0]?.routeHasFigure).toBe(false);
  });

  it("is Gemini for maths with a figure («Figura 2»), the header saying so", async () => {
    const { provider, made } = recording();
    await ask(provider, "Matemática", true);
    expect(made[0]?.model).toBe(ModelRouting.gemini);
    expect(made[0]?.routeHasFigure).toBe(true);
  });

  it("is Gemini for physics and chemistry with no figure, as before", async () => {
    const { provider, made } = recording();
    await ask(provider, "Física e Química A", false);
    expect(made[0]?.model).toBe(ModelRouting.gemini);
  });

  it("is Gemini for any picture while the option is off, its default (Haiku misread MatA 11 live)", async () => {
    const { provider, made } = recording(false);
    await ask(provider, "Matemática", false);
    expect(made[0]?.model).toBe(ModelRouting.gemini);
    expect(made[0]?.routeHasFigure).toBe(true);
    expect(ModelRouting.routesByFigure(null)).toBe(false);
    expect(ModelRouting.routesByFigure("1")).toBe(true);
  });

  it("counts any picture as a figure when the caller doesn't say, as before", async () => {
    const { provider, made } = recording();
    await ask(provider, "Matemática");
    expect(made[0]?.model).toBe(ModelRouting.gemini);
    expect(made[0]?.routeHasFigure).toBe(true);
  });
});

describe("a session's figure", () => {
  const zero = { x: 0, y: 0, width: 0, height: 0 };
  const question: ExamQuestion = {
    label: "2(a)",
    group: "2",
    pageIndex: 0,
    labelBounds: zero,
    bounds: zero,
    text: "(a) Determine a transformada de Laplace inversa",
    groupText: "2. (a) Determine a transformada de Laplace inversa",
    groupLabels: ["2(a)"],
    groupBounds: null,
    startsOnPreviousPage: false,
    statementBounds: null,
    statementPageIndex: null,
  };
  const { provider } = recording();
  const session = (init: { hasFigure?: boolean }) =>
    new QuestionSession(
      { question, images: picture, ...init },
      { provider, config: () => "cheapFirst", subject: "Matemática" },
    );

  it("picks the first model from it, not from the picture", () => {
    expect(session({ hasFigure: false }).firstModelName).toBe(ModelRouting.haiku);
    expect(session({ hasFigure: true }).firstModelName).toBe(ModelRouting.gemini);
    expect(session({}).firstModelName).toBe(ModelRouting.gemini);
  });
});
