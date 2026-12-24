// Changing the solution on screen because the student asked, aloud or in the ask field (Dinis, 2026-12-24): another
// method for all of it («resolve sem derivadas»), one step another way or in more detail, and back to the one before.
// Not a Swift port. A doubt («não percebi o passo 2») is never a change: when in doubt, the tutor explains and the
// solution stays. What the model writes is compared with the solution it replaces before it is shown.

import { latexExpression } from "../illustrations/latexIntegral";
import { tightConnectives } from "../math/latexText";
import { evaluate, tryParseExpression, variables, type Expression } from "../math/expression";
import { requested as asksForAnalogy } from "../metaphors/intent";
import type { JSONSchema } from "../prompts/swiftText";
import { optionLetter } from "../voice/workContext";
import { StepRequests } from "../voice/voiceTutorOpener";
import { compareLists, expectedValues } from "./answerList";
import type { Card, Part, ProblemSolution } from "./problemSolution";
import type { TutorLanguage } from "./solutionRequest";

const fold = (text: string) => text.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase();
const cut = (text: string, limit: number) => Array.from(text).slice(0, limit).join("");

/** What the student's words ask of the solution. Steps count from 0. */
export type ChangePlan =
  | { kind: "none" }
  | { kind: "undo" }
  /** The whole solution, by `method` (its short name, in the student's language; empty when none was named). */
  | { kind: "whole"; method: string }
  | { kind: "step"; step: number; method: string }
  | { kind: "detail"; step: number }
  /** The method asked for can't solve this exercise. `reason` is said and shown to the student. */
  | { kind: "impossible"; reason: string };

/** Words that may ask for a change. Only these are worth the call that tells a change from a doubt. */
const triggers = [
  /\b(?:outr[oa]|different[ea]?|diferentes?)\s+(?:maneira|forma|modo|metodo|processo|caminho|via|way|method|approach)\b/u,
  /\b(?:another|other)\s+(?:way|method|approach)\b|\bdifferently\b/u,
  /\b(?:re)?(?:solve|solves|resolve|resolver|resolves|resolva|resolvas|resolvesse|resolvesses)\b/u,
  /\b(?:refaz|refazer|refazes|refaca|redo|rewrite|reescreve|reescrever|reescreves)\b/u,
  /\b(?:muda|mudar|mudas|troca|trocar|trocas|substitui|altera|alterar|change|replace|switch)\b/u,
  /\b(?:usa|usar|usas|usando|utiliza|utilizar|aplica|aplicar|use|using)\b/u,
  /\b(?:faz|fazer|fazes|do)\b.*\b(?:sem|com|pel[oa]|por|without|with|by)\b/u,
  /\b(?:mais|more)\s+(?:detalhes?|detalhad[oa]s?|pormenor(?:es)?|completo|completa|simples|details?|detailed)\b/u,
  /\b(?:detalha|detalhar|desenvolve|desenvolver|simplifica|simplificar|expand|simplify|simpler)\b/u,
  /\b(?:explica|explicar|explicas|explain)\b.*\b(?:melhor|better)\b/u,
];

const undoWords = [
  /^\s*(?:desfaz|undo)\b/u,
  // «volta à anterior», never «volta ao passo anterior».
  /\b(?:volta|voltar|volte|regressa|repoe)\s+(?:la\s+)?(?:a|para a)\s+(?:anterior|original|primeira|de antes|que estava)\s*(?:resolucao|versao|se faz favor|por favor)?\s*[.!?]*$/u,
  /\b(?:volta|voltar|volte|regressa|repoe|mostra|quero|poe)\b.*\b(?:(?:resolucao|versao)\s+(?:anterior|original|inicial|de antes|que estava)|primeira\s+(?:resolucao|versao))\b/u,
  /\b(?:back|restore|show|bring|want)\b.*\b(?:previous|original|first|old)\s+(?:solution|version|one)\b/u,
];

export const ChangeRequests = {
  /** «Volta à anterior», «desfaz», «go back to the previous one»: told without a call. A step named is not it. */
  asksToUndo(words: string): boolean {
    const text = fold(words);
    return StepRequests.parse(words) === null && undoWords.some((asked) => asked.test(text));
  },

  /** Whether the words may ask for a change at all. An analogy asked for is the lesson's, never a change. */
  mayAsk(words: string): boolean {
    if (asksForAnalogy(words)) return false;
    const text = fold(words);
    return triggers.some((trigger) => trigger.test(text));
  },
};

// MARK: Telling a change from a doubt

const languageName = (language: TutorLanguage) =>
  language === "pt" ? "European Portuguese (pt-PT, never Brazilian)" : "English";

/** The solution's lines as the model reads them, numbered from 1; `formulas` adds each one's LaTeX. */
export function stepLines(part: Part, formulas: boolean): string[] {
  const cards = part.cards ?? [];
  if (cards.length === 0) return part.steps.map((step, index) => `Step ${index + 1}: ${step}`);
  return cards.map(
    (card, index) => `Step ${index + 1}: ${card.title}${formulas && card.latex !== "" ? ` | ${card.latex}` : ""}`,
  );
}

export const ChangePlanPrompt = {
  timeout: 12,
  /** The verdict is short, but the server lets the model think with up to half of this: at 300 some came back empty. */
  maxTokens: 2_000,
  system: (language: TutorLanguage) =>
    "A student is looking at the worked solution of an exercise and said something about it. Decide whether they ask " +
    "to CHANGE the written solution. Reply with JSON only.\n" +
    '- "action":\n' +
    '  "whole": they want the exercise solved by another method, or without or with a named tool ("resolve sem ' +
    'derivadas", "faz isto pela regra de Cramer", "resolve de outra maneira").\n' +
    '  "step": they want ONE step done another way ("faz o passo 3 de outra maneira").\n' +
    '  "detail": they want ONE step written better or with more detail ("explica melhor o passo 2", "põe mais ' +
    'detalhe no passo 1").\n' +
    '  "impossible": they ask for a method that clearly cannot solve this exercise.\n' +
    '  "none": anything else: a doubt ("não percebi o passo 2"), a question about a method ("porque não usas a ' +
    'fórmula resolvente?", "posso usar a regra da cadeia aqui?", "há outra maneira de fazer isto?"), a request to be told again in other words ' +
    '("explica de outra maneira"), a hint, small talk. When unsure, "none".\n' +
    '- "step": the number of the step, from 1, for "step" and "detail"; otherwise null. A step they only point at ' +
    '("esta conta da raiz") is the one it matches; if none matches, use "none".\n' +
    '- "method": the short name of the method to use, two to six words. For "whole" and "step", the one the ' +
    "student named; when they named none, choose one that really differs from the steps shown and suits the student's " +
    'level: for "whole" one that solves the exercise, for "step" one that gets the result of that step alone, from the ' +
    'same data. For the other actions "".\n' +
    '- "reason": for "impossible", one short sentence to the student saying why that method does not work here. ' +
    'Otherwise "".\n' +
    `Write "method" and "reason" in ${languageName(language)}, plain words with no LaTeX.`,
  user(words: string, exercise: string, part: Part): string {
    return (
      `The student said:\n${cut(words, 400)}\n\nExercise:\n${cut(exercise, 3_000)}\n\n` +
      `Asked: ${part.asks}\nThe solution on screen:\n${cut(stepLines(part, true).join("\n"), 3_000)}`
    );
  },
  schema: {
    type: "object",
    additionalProperties: false,
    required: ["action", "step", "method", "reason"],
    properties: {
      action: { type: "string", enum: ["none", "whole", "step", "detail", "impossible"] },
      step: { type: ["integer", "null"] },
      method: { type: "string" },
      reason: { type: "string" },
    },
  } as JSONSchema,
};

/** The model's verdict for a solution of `stepCount` steps. Anything that doesn't hold together is no change. */
export function decodeChangePlan(value: unknown, stepCount: number): ChangePlan {
  if (typeof value !== "object" || value === null) return { kind: "none" };
  const record = value as Record<string, unknown>;
  const text = (key: string) => (typeof record[key] === "string" ? cut((record[key] as string).trim(), 200) : "");
  const number = record["step"];
  const step =
    typeof number === "number" && Number.isInteger(number) && number >= 1 && number <= stepCount ? number - 1 : null;
  switch (record["action"]) {
    case "whole":
      return { kind: "whole", method: text("method") };
    case "step":
      return step === null ? { kind: "none" } : { kind: "step", step, method: text("method") };
    case "detail":
      return step === null ? { kind: "none" } : { kind: "detail", step };
    case "impossible":
      return text("reason") === "" ? { kind: "none" } : { kind: "impossible", reason: text("reason") };
    default:
      return { kind: "none" };
  }
}

/** Development without the API: the plain cases, told by their words. */
export function mockChangePlan(words: string, stepCount: number): ChangePlan {
  const request = StepRequests.parse(words);
  const step = request ? StepRequests.index(request, stepCount) : null;
  const text = fold(words);
  if (step !== null)
    return /melhor|detalh|better|detail/u.test(text) ? { kind: "detail", step } : { kind: "step", step, method: "" };
  if (request || /^explica/u.test(text)) return { kind: "none" };
  return { kind: "whole", method: "" };
}

// MARK: The whole solution, another way

export const alternativeNote = {
  /** How the note added to the exercise starts (`TutorLanguage.ownText` leaves it out of the exam's own words). */
  start: "\n\nThe student already has a solution and asks for another one.",
  /**
   * Added to the exercise. The answer already found is never told, so the two can be compared. `keeping`: the steps
   * before this one (from 0) stay as they are.
   */
  text(options: { words: string; method: string; part: Part; keeping?: number }): string {
    const { part, keeping = 0 } = options;
    const method = options.method.trim();
    let note = `${alternativeNote.start} They said: "${cut(options.words.replace(/\s+/gu, " ").trim(), 400)}".`;
    if (method !== "") note += ` Method to use: ${method}.`;
    if (keeping > 0) {
      note +=
        ` Keep steps 1 to ${keeping} exactly as written below, do step ${keeping + 1} the way they ask, and go on ` +
        `from there to the answer.\n${stepLines(part, true).slice(0, keeping).join("\n")}`;
    } else {
      note +=
        " Solve it that way from the start, not by the steps below, and name the method in the first step's title. " +
        `Work the result out again yourself.\nSteps of the solution they have:\n${stepLines(part, false).join("\n")}`;
    }
    return note;
  },
};

// MARK: One step

export interface StepRewrite {
  title: string;
  note: string;
  latex: string;
  say: string;
  quotes: string[];
}

export const StepRewritePrompt = {
  timeout: 60,
  maxTokens: 2_500,
  system: (language: TutorLanguage) =>
    "You rewrite ONE step of a worked solution a student has on screen. The other steps stay as they are, so this " +
    "step must start from the same data and end on exactly the same result, written the same way. Reply with JSON only.\n" +
    '- "title": what the step does, three to eight words.\n' +
    '- "latex": the step\'s formula in LaTeX with no dollar signs, one calculation per line, lines separated by ' +
    "\\\\. The last line ends on the result the step already had. Empty only when the step has no formula.\n" +
    '- "note": why the step is taken, in one to three short sentences; maths inside single dollar signs.\n' +
    '- "say": the same reason as spoken words, with no symbols and no LaTeX.\n' +
    '- "quotes": the data this step uses, copied word for word from the exercise; [] when none.\n' +
    "With more detail: write the calculations the step skipped, one at a time. Another way: use the other method for " +
    "this step only. Never invent a value.\n" +
    `Write every text in ${languageName(language)}.`,
  user(options: { words: string; exercise: string; part: Part; step: number; method: string | null }): string {
    const { part, step } = options;
    const card = part.cards?.[step];
    const how =
      options.method === null
        ? "Write it with more detail."
        : `Do it another way${options.method.trim() === "" ? "" : `: ${options.method.trim()}`}.`;
    return (
      `Exercise:\n${cut(options.exercise, 6_000)}\n\nThe solution on screen:\n${stepLines(part, true).join("\n")}\n\n` +
      `Rewrite step ${step + 1}. ${how}\nThe student said: ${cut(options.words, 400)}\n` +
      `The step now:\nTitle: ${card?.title ?? ""}\nNote: ${card?.note ?? ""}\nFormula: ${card?.latex ?? ""}`
    );
  },
  schema: {
    type: "object",
    additionalProperties: false,
    required: ["title", "latex", "note", "say", "quotes"],
    properties: {
      title: { type: "string" },
      latex: { type: "string" },
      note: { type: "string" },
      say: { type: "string" },
      quotes: { type: "array", items: { type: "string" } },
    },
  } as JSONSchema,
};

export function decodeStepRewrite(value: unknown): StepRewrite {
  if (typeof value !== "object" || value === null) throw new Error("step rewrite is not an object");
  const record = value as Record<string, unknown>;
  const text = (key: string) => (typeof record[key] === "string" ? (record[key] as string).trim() : "");
  if (text("title") === "" || (text("note") === "" && text("latex") === "")) throw new Error("step rewrite is empty");
  const quotes = Array.isArray(record["quotes"])
    ? record["quotes"].filter((quote): quote is string => typeof quote === "string")
    : [];
  return {
    title: text("title"),
    note: text("note"),
    latex: tightConnectives(text("latex").replace(/^\$+|\$+$/gu, "")),
    say: text("say"),
    quotes,
  };
}

/** The solution with one card of `label`'s part rewritten; what the card shows on the figure is kept. */
export function withStep(solution: ProblemSolution, part: Part, step: number, rewrite: StepRewrite): ProblemSolution {
  const cards = part.cards ?? [];
  const card: Card = {
    ...cards[step]!,
    title: rewrite.title,
    note: rewrite.note === "" ? null : rewrite.note,
    latex: rewrite.latex,
    branches: null,
    say: rewrite.say === "" ? null : rewrite.say,
    quotes: rewrite.quotes,
  };
  const changed: Part = {
    ...part,
    cards: cards.map((old, index) => (index === step ? card : old)),
    // The same steps in plain words, where the solution has them one for one.
    steps:
      part.steps.length === cards.length
        ? part.steps.map((old, index) => (index === step ? rewrite.title : old))
        : part.steps,
  };
  return { ...solution, parts: solution.parts.map((each) => (each === part ? changed : each)) };
}

// MARK: Does it still give the same?

export type Outcome = "same" | "different" | "unknown";

const compact = (latex: string) =>
  latex
    .replace(/\\(?:left|right|displaystyle|boxed|quad|qquad|[,;:!])(?![a-zA-Z])/gu, "")
    .replace(/\\[dt]frac/gu, "\\frac")
    .replace(/[\s{}&.;]/gu, "");

/** A formula's last side: what the step gives. */
function resultOf(latex: string): string {
  // The rows of a matrix are one side, not lines of the calculation.
  if (/\\begin\{(?:[pbvBV]?matrix|cases|array)\}/u.test(latex)) return (latex.split("=").at(-1) ?? "").trim();
  const plain = latex.replace(/\\(?:begin|end)\{[a-z]+\*?\}/gu, " ");
  const lines = plain.split(/\\\\(?:\[[^\]]*\])?/u).filter((line) => line.trim() !== "");
  const sides = (lines.at(-1) ?? "").split(/=|\\approx(?![a-zA-Z])|≈/u);
  return (sides.at(-1) ?? "").trim();
}

/** Two values taken as one: rounding aside for numbers, at a few points for letters. */
function agree(a: Expression, b: Expression): boolean {
  const names = [...new Set([...variables(a), ...variables(b)])];
  if (names.length === 0) {
    const [x, y] = [evaluate(a, {}), evaluate(b, {})];
    if (!Number.isFinite(x) || !Number.isFinite(y)) return false;
    // Whole numbers are exact; others may be rounded at another decimal place.
    const room = Number.isInteger(x) && Number.isInteger(y) ? 1e-9 : 0.005;
    return Math.abs(x - y) <= room * Math.max(Math.abs(x), Math.abs(y));
  }
  let compared = 0;
  for (let attempt = 0; attempt < 12 && compared < 5; attempt += 1) {
    const values = Object.fromEntries(
      names.map((name, index) => [name, 0.37 + (0.61 * ((attempt * 7 + index * 3) % 11)) / 11]),
    );
    const [x, y] = [evaluate(a, values), evaluate(b, values)];
    if (!Number.isFinite(x) || !Number.isFinite(y)) continue;
    compared += 1;
    if (Math.abs(x - y) > 1e-6 * Math.max(1, Math.abs(x), Math.abs(y))) return false;
  }
  return compared > 0;
}

const quietly = <T>(read: () => T): T | null => {
  try {
    return read();
  } catch {
    return null;
  }
};

export const SameResult = {
  /** Whether two answers to the same part say the same; «unknown» when the app can't tell (words, a drawing). */
  ofAnswers(before: Part, after: Part, hasOptions: boolean): Outcome {
    if (hasOptions) {
      const [old, now] = [optionLetter(before.answer.text), optionLetter(after.answer.text)];
      if (old !== null && now !== null) return old === now ? "same" : "different";
    }
    const text = (part: Part) => fold(part.answer.text).replace(/[\s.]/gu, "");
    if (text(before) !== "" && text(before) === text(after)) return "same";
    // Any function that solves the equation is right, whatever its constants are called.
    if (before.equation !== null || after.equation !== null) return "unknown";
    const [old, now] = [expectedValues(before.answer.expression), expectedValues(after.answer.expression)];
    if (!old || !now) return "unknown";
    const outcome = quietly(() => compareLists(now, old, agree));
    return outcome === null ? "unknown" : outcome === "matches" ? "same" : "different";
  },

  /** Whether a rewritten step ends where the old one did, so the steps after it still follow. */
  ofSteps(before: string, after: string): Outcome {
    if (before.trim() === "") return "same";
    if (after.trim() === "") return "different";
    const [old, now] = [resultOf(before), resultOf(after)];
    if (compact(old) === compact(now)) return "same";
    const read = (side: string) => quietly(() => tryParseExpression(latexExpression(side)));
    const [a, b] = [read(old), read(now)];
    if (!a || !b) return "unknown";
    const same = quietly(() => agree(a, b));
    return same === null ? "unknown" : same ? "same" : "different";
  },
};

// MARK: What the mascot says

/** The mascot's line when a change starts or ends, in the tutor's language. */
export const ChangeLines = {
  starting(plan: ChangePlan, language: TutorLanguage): string | null {
    const pt = language === "pt";
    if (plan.kind === "whole") return pt ? "Vou tentar por outro caminho." : "Let me try another way.";
    if (plan.kind === "step")
      return pt
        ? `Vou fazer o passo ${plan.step + 1} de outra maneira.`
        : `Let me do step ${plan.step + 1} another way.`;
    if (plan.kind === "detail")
      return pt ? `Vou pôr mais detalhe no passo ${plan.step + 1}.` : `Let me add detail to step ${plan.step + 1}.`;
    return null;
  },
  ending(outcome: ChangeOutcome, language: TutorLanguage): string | null {
    const pt = language === "pt";
    switch (outcome.kind) {
      case "changed":
        if (outcome.step !== null)
          return pt ? `Já está, vê o passo ${outcome.step + 1}.` : `Done, look at step ${outcome.step + 1}.`;
        return pt ? "Já está, tens aqui a nova resolução." : "Done, here is the new solution.";
      case "undone":
        return pt ? "Aqui está a resolução anterior." : "Here is the previous solution.";
      case "nothingToUndo":
        return pt
          ? "Esta é a primeira resolução, não há nenhuma antes."
          : "This is the first solution, there is none before it.";
      case "impossible":
        return outcome.reason;
      case "kept":
        return pt
          ? "Por esse caminho não cheguei a um resultado seguro, por isso deixei a resolução como estava."
          : "I couldn't reach a result I trust that way, so I left the solution as it was.";
      default:
        return null;
    }
  },
};

/** How a request ended. */
export type ChangeOutcome =
  /** Not a change: the words go to the tutor, as before. */
  | { kind: "none" }
  /** `step`: the step rewritten, from 0; null when the whole solution is new. */
  | { kind: "changed"; step: number | null; method: string; detail: boolean }
  | { kind: "undone" }
  | { kind: "nothingToUndo" }
  | { kind: "impossible"; reason: string }
  /** The new one didn't pass the checks or gave another result: the old one stays. */
  | { kind: "kept" }
  | { kind: "failed"; error: unknown }
  | { kind: "cancelled" };
