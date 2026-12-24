// What the student asks of the solution on screen, and what the app accepts in its place.

import { describe, expect, it } from "vitest";
import { DiskCache, type DataFiles } from "../ai/diskCache";
import { ModelError, type CompleteRequest, type ModelClient, type ModelOptions } from "../ai/modelClient";
import { AISettings } from "../ai/modelRouting";
import { decodeProblemSolution, type ProblemSolution } from "./problemSolution";
import type { ExamQuestion } from "./questionDetector";
import { QuestionSession } from "./questionSession";
import {
  alternativeNote,
  ChangePlanPrompt,
  ChangeRequests,
  decodeChangePlan,
  decodeStepRewrite,
  SameResult,
  StepRewritePrompt,
} from "./solutionChange";
import { SolutionProvider } from "./solutionProvider";
import { TutorLanguage } from "./solutionRequest";

describe("ChangeRequests", () => {
  it("asks the model only about words that may ask for a change", () => {
    for (const words of [
      "resolve de outra maneira",
      "Resolve isto sem derivadas",
      "faz o passo 3 de outra forma",
      "usa a fórmula resolvente",
      "refaz isto",
      "explica melhor o passo 2",
      "põe mais detalhe aqui",
      "simplifica o passo 1",
      "solve it another way",
      "do step 2 without calculus",
      "podes mudar o método?",
    ])
      expect(ChangeRequests.mayAsk(words), words).toBe(true);
  });

  it("leaves doubts and questions to the tutor with no call", () => {
    for (const words of [
      "não percebi o passo 2",
      "explica o ponto 1",
      "porque é que aqui fica negativo?",
      "what is x0?",
      "e porquê?",
      "usa uma analogia",
    ])
      expect(ChangeRequests.mayAsk(words), words).toBe(false);
  });

  it("knows when the student wants the solution before", () => {
    for (const words of [
      "volta à anterior",
      "Volta para a original.",
      "mostra a resolução anterior",
      "quero a primeira resolução",
      "desfaz",
      "go back to the previous solution",
      "undo",
    ])
      expect(ChangeRequests.asksToUndo(words), words).toBe(true);
    for (const words of [
      "volta ao passo anterior",
      "volta ao passo 2",
      "mostra a função original",
      "show me the first derivative",
      "porque é que a anterior estava errada?",
    ])
      expect(ChangeRequests.asksToUndo(words), words).toBe(false);
  });
});

describe("the change plan", () => {
  it("counts steps from 0 and drops one that isn't there", () => {
    expect(decodeChangePlan({ action: "step", step: 3, method: "gráfico", reason: "" }, 3)).toEqual({
      kind: "step",
      step: 2,
      method: "gráfico",
    });
    expect(decodeChangePlan({ action: "detail", step: 4, method: "", reason: "" }, 3)).toEqual({ kind: "none" });
    expect(decodeChangePlan({ action: "step", step: null, method: "", reason: "" }, 3)).toEqual({ kind: "none" });
  });

  it("takes anything unreadable for a doubt", () => {
    expect(decodeChangePlan(null, 3)).toEqual({ kind: "none" });
    expect(decodeChangePlan({ action: "rewrite everything" }, 3)).toEqual({ kind: "none" });
    expect(decodeChangePlan({ action: "impossible", reason: " " }, 3)).toEqual({ kind: "none" });
  });
});

const part = (answer: string, expression: string | null = null, equation: unknown = null) =>
  decodeProblemSolution({
    subject: "",
    parts: [{ label: "1", asks: "", hint: "", steps: [], answer: { text: answer, expression }, equation }],
  }).parts[0]!;

describe("SameResult", () => {
  it("compares answers by option, by value and by function", () => {
    expect(SameResult.ofAnswers(part("(B) 2"), part("(B)"), true)).toBe("same");
    expect(SameResult.ofAnswers(part("(B) 2"), part("(C) 3"), true)).toBe("different");
    expect(SameResult.ofAnswers(part("x = 2 ou x = 3", "2, 3"), part("S = {3, 2}", "3, 2"), false)).toBe("same");
    expect(SameResult.ofAnswers(part("x = 2", "2"), part("x = 5", "5"), false)).toBe("different");
    expect(SameResult.ofAnswers(part("a", "(x+1)^2"), part("b", "x^2+2*x+1"), false)).toBe("same");
    expect(SameResult.ofAnswers(part("a", "1.44"), part("b", "1.439"), false)).toBe("same");
    expect(SameResult.ofAnswers(part("a", "200"), part("b", "201"), false)).toBe("different");
  });

  it("does not judge words or the constants of a differential equation", () => {
    expect(SameResult.ofAnswers(part("O poeta exalta o mar"), part("O mar é exaltado"), false)).toBe("unknown");
    expect(SameResult.ofAnswers(part("a", "C*exp(x)", {}), part("b", "K*exp(x)", {}), false)).toBe("unknown");
  });

  it("holds a rewritten step to the result of the old one", () => {
    expect(SameResult.ofSteps("x = \\frac{4}{2} = 2", "x = \\dfrac{8 - 4}{2} \\\\ x = 2")).toBe("same");
    expect(SameResult.ofSteps("x = 2", "x = 3")).toBe("different");
    expect(SameResult.ofSteps("f'(x) = 2x + 2", "f'(x) = 2(x + 1)")).toBe("same");
    expect(SameResult.ofSteps("x = 2", "")).toBe("different");
    // A matrix is compared whole, not by its last row.
    expect(
      SameResult.ofSteps(
        "A = \\begin{pmatrix} 1 & 2 \\\\ 3 & 4 \\end{pmatrix}",
        "A = \\begin{pmatrix} 9 & 9 \\\\ 3 & 4 \\end{pmatrix}",
      ),
    ).not.toBe("same");
  });
});

describe("the prompts", () => {
  it("never tell the answer already found, and leave the exam's language alone", () => {
    const solved = first().parts[0]!;
    const note = alternativeNote.text({ words: "sem fórmula", method: "soma e produto", part: solved });
    expect(note).toContain("soma e produto");
    expect(note).toContain(solved.cards![0]!.title);
    expect(note).not.toContain(solved.answer.text);
    expect(TutorLanguage.ownText("Resolve a equação." + note)).toBe("Resolve a equação.");
  });

  it("keep the steps before the one asked about", () => {
    const note = alternativeNote.text({ words: "w", method: "m", part: first().parts[0]!, keeping: 1 });
    expect(note).toContain("Keep steps 1 to 1");
    expect(note).toContain("Step 1:");
    expect(note).not.toContain("Step 2:");
  });

  it("ask for pt-PT", () => {
    expect(ChangePlanPrompt.system("pt")).toContain("pt-PT");
    expect(StepRewritePrompt.system("en")).toContain("English");
  });

  it("refuse an empty rewrite", () => {
    expect(() => decodeStepRewrite({ title: "", latex: "", note: "" })).toThrow();
  });
});

// MARK: On the stage

const exercise = "1. Resolve a equação x^2 - 5x + 6 = 0.";

function solutionWith(options: { titles: string[]; latex: string[]; answer: string; expression: string }) {
  return {
    subject: "Matemática A",
    parts: [
      {
        label: "1",
        asks: "Resolver a equação.",
        hint: "h",
        steps: [],
        cards: options.titles.map((title, index) => ({ title, note: "Porque sim.", latex: options.latex[index] })),
        answer: { text: options.answer, expression: options.expression },
      },
    ],
    checks: [
      { kind: "equal", left: "2^2-5*2+6", right: "0" },
      { kind: "equal", left: "3^2-5*3+6", right: "0" },
    ],
  };
}
const firstJSON = solutionWith({
  titles: ["Calcular o discriminante", "Aplicar a fórmula"],
  latex: ["\\Delta = 25 - 24 = 1", "x = \\frac{5 \\pm 1}{2}"],
  answer: "x = 2 ou x = 3",
  expression: "2, 3",
});
const first = () => decodeProblemSolution(firstJSON);
const factored = solutionWith({
  titles: ["Fatorizar", "Lei do anulamento do produto"],
  latex: ["(x-2)(x-3) = 0", "x = 2 \\vee x = 3"],
  answer: "S = {2, 3}",
  expression: "2, 3",
});
const wrong = solutionWith({
  titles: ["Fatorizar", "Lei do anulamento do produto"],
  latex: ["(x-1)(x-6) = 0", "x = 1 \\vee x = 6"],
  answer: "S = {1, 6}",
  expression: "1, 6",
});

type Call = { schema: string; options: ModelOptions; request: CompleteRequest };

/** A session with `first` on screen, and a model that answers each call by its schema's name. */
async function stage(answer: (call: Call, solves: number) => unknown) {
  const calls: Call[] = [];
  const files = new Map<string, string>();
  const data: DataFiles = {
    read: async (name) => files.get(name) ?? null,
    write: async (name, contents) => void files.set(name, contents),
  };
  let solves = 0;
  const provider = new SolutionProvider({
    solutions: new DiskCache<ProblemSolution>("solutions.json", 100, data),
    escalated: new DiskCache<boolean>("escalated-answers.json", 300, data),
    client: (options) =>
      ({
        complete: async (request: CompleteRequest) => {
          const call = { schema: request.schemaName, options, request };
          calls.push(call);
          if (request.schemaName === "solution") solves += 1;
          const reply = solves === 1 && request.schemaName === "solution" ? firstJSON : await answer(call, solves - 1);
          return { content: JSON.stringify(reply), cost: 0 };
        },
      }) as unknown as ModelClient,
    hasCredentials: () => false,
    config: () => "cheapFirst",
    plan: () => "paid",
    language: () => "Portuguese (Portugal)",
    sleep: async () => {},
  });
  const zero = { x: 0, y: 0, width: 0, height: 0 };
  const question: ExamQuestion = {
    label: "1",
    group: "1",
    pageIndex: 0,
    labelBounds: zero,
    bounds: zero,
    text: exercise,
    groupText: exercise,
    groupLabels: ["1"],
    groupBounds: null,
    startsOnPreviousPage: false,
    statementBounds: null,
    statementPageIndex: null,
  };
  const session = new QuestionSession(
    { question },
    { provider, config: () => "cheapFirst", subject: "Matemática A", language: () => "Portuguese (Portugal)" },
  );
  session.choose("solution");
  for (let tries = 0; tries < 200 && session.state.kind !== "ready"; tries += 1)
    await new Promise((resolve) => setTimeout(resolve, 5));
  expect(session.isConfirmed).toBe(true);
  calls.length = 0;
  return { session, calls };
}

const titles = (session: QuestionSession) => session.part!.cards!.map((card) => card.title);

describe("QuestionSession.requestChange", () => {
  it("solves it by the method asked for, and goes back", async () => {
    const { session, calls } = await stage(({ schema }) =>
      schema === "changePlan" ? { action: "whole", step: null, method: "fatorização", reason: "" } : factored,
    );
    const plans: string[] = [];
    const key = session.solutionKey;
    const outcome = await session.requestChange("resolve de outra maneira", {
      onPlan: (plan) => plans.push(plan.kind),
    });
    expect(outcome).toEqual({ kind: "changed", step: null, method: "fatorização", detail: false });
    expect(plans).toEqual(["whole"]);
    expect(titles(session)[0]).toBe("Fatorizar");
    expect(session.isConfirmed).toBe(true);
    // As many steps as before, still a new solution to bring in.
    expect(session.solutionKey).not.toBe(key);
    expect(calls.at(-1)!.request.user).toContain("Method to use: fatorização");
    expect(calls.at(-1)!.request.user).not.toContain("x = 2 ou x = 3");

    expect((await session.requestChange("volta à anterior")).kind).toBe("undone");
    expect(titles(session)[0]).toBe("Calcular o discriminante");
    expect(calls.length).toBe(2);
    expect((await session.requestChange("volta à anterior")).kind).toBe("nothingToUndo");
  });

  it("asks the stronger model when the result is another, and keeps the solution when it is still another", async () => {
    const { session, calls } = await stage(({ schema }) =>
      schema === "changePlan" ? { action: "whole", step: null, method: "fatorização", reason: "" } : wrong,
    );
    expect((await session.requestChange("resolve de outra maneira")).kind).toBe("kept");
    expect(calls.filter((call) => call.schema === "solution").at(-1)!.options.model).toBe(AISettings.strongModel);
    expect(titles(session)[0]).toBe("Calcular o discriminante");
    expect(session.canUndoChange).toBe(false);
  });

  it("rewrites one step and leaves the others", async () => {
    const { session, calls } = await stage(({ schema }) =>
      schema === "changePlan"
        ? { action: "detail", step: 1, method: "", reason: "" }
        : {
            title: "Calcular o discriminante, conta a conta",
            latex: "\\Delta = (-5)^2 - 4 \\times 1 \\times 6 \\\\ \\Delta = 25 - 24 \\\\ \\Delta = 1",
            note: "Usa-se $b^2 - 4ac$.",
            say: "Usa-se o discriminante.",
            quotes: [],
          },
    );
    const outcome = await session.requestChange("explica melhor o passo 1");
    expect(outcome).toEqual({ kind: "changed", step: 0, method: "", detail: true });
    expect(titles(session)).toEqual(["Calcular o discriminante, conta a conta", "Aplicar a fórmula"]);
    expect(session.selectedStep).toBe(0);
    expect(session.visibleSolutionSteps).toBe(2);
    expect(calls.map((call) => call.schema)).toEqual(["changePlan", "stepRewrite"]);
  });

  it("keeps a step whose rewrite ends on another value", async () => {
    const { session } = await stage(({ schema }) =>
      schema === "changePlan"
        ? { action: "detail", step: 1, method: "", reason: "" }
        : { title: "Outro", latex: "\\Delta = 25 - 20 = 5", note: "n", say: "", quotes: [] },
    );
    expect((await session.requestChange("mais detalhe no passo 1")).kind).toBe("kept");
    expect(titles(session)[0]).toBe("Calcular o discriminante");
  });

  it("solves on from a step whose other way no longer leads to the next one", async () => {
    const { session, calls } = await stage(({ schema }) =>
      schema === "changePlan"
        ? { action: "step", step: 2, method: "soma e produto", reason: "" }
        : schema === "stepRewrite"
          ? { title: "Soma e produto", latex: "S = 5", note: "n", say: "", quotes: [] }
          : factored,
    );
    expect((await session.requestChange("faz o passo 2 de outra maneira")).kind).toBe("changed");
    expect(calls.at(-1)!.request.user).toContain("Keep steps 1 to 1");
    expect(titles(session)[0]).toBe("Fatorizar");
  });

  it("leaves a doubt to the tutor, with no call when its words can't be a change", async () => {
    const { session, calls } = await stage(() => ({ action: "none", step: null, method: "", reason: "" }));
    expect((await session.requestChange("não percebi o passo 2")).kind).toBe("none");
    expect(calls.length).toBe(0);
    expect((await session.requestChange("porque não usas a regra de Ruffini?")).kind).toBe("none");
    expect(calls.length).toBe(1);
    expect(session.change).toBeNull();
  });

  it("explains instead of failing when the plan can't be read, but says a refusal", async () => {
    let failure: unknown = new ModelError({ kind: "network", reason: "offline" });
    const { session } = await stage(() => {
      throw failure;
    });
    expect((await session.requestChange("resolve de outra maneira")).kind).toBe("none");
    failure = new ModelError({ kind: "signedOut" });
    expect((await session.requestChange("resolve de outra maneira")).kind).toBe("failed");
    expect(titles(session)[0]).toBe("Calcular o discriminante");
  });

  it("says why a method can't be used", async () => {
    const reason = "A regra de Cramer é para sistemas de equações.";
    const { session } = await stage(() => ({ action: "impossible", step: null, method: "", reason }));
    expect(await session.requestChange("resolve pela regra de Cramer")).toEqual({ kind: "impossible", reason });
  });

  it("changes nothing before the solution was seen, nor after the stage closed", async () => {
    const { session, calls } = await stage(async ({ schema }) => {
      if (schema === "solution") session.cancel();
      return schema === "changePlan" ? { action: "whole", step: null, method: "m", reason: "" } : factored;
    });
    session.sawSolution = false;
    expect((await session.requestChange("resolve de outra maneira")).kind).toBe("none");
    expect(calls.length).toBe(0);
    session.sawSolution = true;
    expect((await session.requestChange("resolve de outra maneira")).kind).toBe("cancelled");
    expect(titles(session)[0]).toBe("Calcular o discriminante");
  });
});
