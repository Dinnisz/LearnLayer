// A question read from the screen: its label and parts (Dinis, 2026-11-25: MatA 2026 2.1 kept the label «2», and the
// model's part «2», the definition of f, was shown as its answer).

import { describe, expect, it } from "vitest";
import { decodeProblemSolution } from "../problems/problemSolution";
import { QuestionSessionRules } from "../problems/questionSession";
import { examQuestionFromScreen, type ScreenQuestion } from "./screenQuestion";

const screen = (text: string, focus: string): ScreenQuestion =>
  ({
    text,
    frame: { x: 0, y: 0, width: 600, height: 300 },
    appName: "Microsoft Edge",
    bundleID: "msedge.exe",
    hasImage: false,
    method: "text-range",
    focus,
  }) as ScreenQuestion;

const group = [
  "2. Seja f a função, de domínio ℝ, definida por",
  "f(x) = 4 − e^(3−x)(x + 1) − x²/2 se x ≤ 3; (e^(x−3) − 1)/(x² − 9) se x > 3",
  "Resolva os itens 2.1., 2.2. e 2.3. sem recorrer à calculadora.",
  "2.1. Averigue se a função f é contínua em x = 3.",
  "2.2. Estude, no intervalo ]−∞, 3[, a função f quanto à monotonia.",
].join("\n");

describe("a group's numbered items read from the screen", () => {
  it("are its parts, and the one under the pointer is the question", () => {
    const question = examQuestionFromScreen(screen(group, "Estude, no intervalo ]−∞, 3[, a função f"));
    expect(question.group).toBe("2");
    expect(question.groupLabels).toEqual(["2.1.", "2.2."]);
    expect(question.label).toBe("2.2.");
    expect(examQuestionFromScreen(screen(group, "Averigue se a função f é contínua")).label).toBe("2.1.");
  });

  it("is the one item under a statement when the pointer's words aren't found", () => {
    const one = group.split("\n").slice(0, 4).join("\n");
    expect(examQuestionFromScreen(screen(one, "")).label).toBe("2.1.");
  });

  it("gets the item's answer, never the group's definition", () => {
    const question = examQuestionFromScreen(screen(group, "Averigue se a função f é contínua"));
    const solution = decodeProblemSolution({
      subject: "Matemática A",
      parts: [
        { label: "2", asks: "a", hint: "h", steps: [], answer: { text: "f(x) = …", expression: null } },
        { label: "2.1", asks: "a", hint: "h", steps: [], answer: { text: "Não é contínua.", expression: null } },
      ],
    });
    expect(QuestionSessionRules.part(question.label, solution, question.groupLabels, true)?.label).toBe("2.1");
  });

  it("keeps lettered parts as before", () => {
    const lettered = examQuestionFromScreen(screen("3. Considere.\na) Calcule x.\nb) Calcule y.", "Calcule y."));
    expect(lettered.label).toBe("b)");
    expect(examQuestionFromScreen(screen("Quanto é 2 + 2?", "")).label).toBe("Q");
  });
});
