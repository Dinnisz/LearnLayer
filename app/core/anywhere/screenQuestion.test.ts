// A question read from the screen: its label and parts (Dinis, 2026-11-25: MatA 2026 2.1 kept the label «2», and the
// model's part «2», the definition of f, was shown as its answer).

import { describe, expect, it } from "vitest";
import { decodeProblemSolution } from "../problems/problemSolution";
import { QuestionSessionRules } from "../problems/questionSession";
import { clickedPartLetter, examQuestionFromScreen, partStrips, type ScreenQuestion } from "./screenQuestion";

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

describe("the part clicked, from where the lines stand on the picture", () => {
  const row = (text: string, x: number, y: number) => ({ text, rect: { x, y, width: text.length * 7, height: 16 } });
  const lines = [
    row("5. Considere a função f.", 40, 100),
    row("a) Calcule f(2).", 60, 130),
    row("b) Determine os zeros de f", 60, 160),
    row("no intervalo dado.", 80, 180),
    row("c) Mostre que f é par.", 60, 210),
    row("d) Resolva f(x) = 0.", 360, 212),
  ];

  it("is the last one that starts at the click's height or above it", () => {
    expect(clickedPartLetter(lines, { x: 100, y: 138 })).toBe("a");
    expect(clickedPartLetter(lines, { x: 100, y: 188 })).toBe("b");
    expect(clickedPartLetter(lines, { x: 100, y: 218 })).toBe("c");
    expect(clickedPartLetter(lines, { x: 400, y: 218 })).toBe("d");
    // On the statement: the whole question.
    expect(clickedPartLetter(lines, { x: 100, y: 108 })).toBeNull();
  });

  it("is what the model is asked, with the rest as context", () => {
    const text = lines.map((line) => line.text).join("\n");
    const question = examQuestionFromScreen({ ...screen(text, ""), clickedPart: "b" });
    expect(question.label).toBe("b)");
    expect(QuestionSessionRules.solveLabels(question.label, question.groupLabels)).toEqual(["b)"]);
    expect(question.groupText).toContain("Considere a função f");
    // The app's focus is the whole block: the picture still says which part.
    expect(examQuestionFromScreen({ ...screen(text, text), clickedPart: "c" }).label).toBe("c)");
    expect(examQuestionFromScreen({ ...screen(text, ""), clickedPart: null }).label).toBe("5");
  });

  it("is still known when its letter was misread", () => {
    // Preview at one zoom: «b)» came out of the picture as «•)», and the click on it was solved as a).
    const misread = lines.map((line) => ({ ...line, text: line.text.replace("b)", "•)") }));
    expect(clickedPartLetter(misread, { x: 100, y: 168 })).toBe("b");
    expect(clickedPartLetter(misread, { x: 100, y: 138 })).toBe("a");
    // With another part missing beside it, the order doesn't say which one it is.
    const unsure = misread.filter((line) => !line.text.startsWith("c)"));
    expect(clickedPartLetter(unsure, { x: 100, y: 168 })).toBe("a");
    // The app's own text under the pointer is that part alone: it says it better than the picture.
    const text =
      "Problema 5\nConsidere o circuito.\na) Indique o número de nós. b) Determine a resistência. c) Calcule Vab.";
    const focus = "b) Determine a resistência.";
    expect(examQuestionFromScreen({ ...screen(text, focus), clickedPart: "a" }).label).toBe("b)");
    expect(examQuestionFromScreen({ ...screen(text, focus), clickedPart: null }).label).toBe("b)");
  });

  it("is found inside a text that lost its line breaks", () => {
    // A scanned page in Preview: its text comes joined by spaces, and the click on b) was solved as a).
    const text =
      "Considere o circuito da figura. a) Indique o número de nós, ramos e malhas elementares do circuito. " +
      "b) Determine a resistência de Thévenin vista dos terminais a-b. c) Determine a contribuição da fonte (a tensão). " +
      "d) Desenhe o circuito equivalente de Norton.";
    const question = examQuestionFromScreen({ ...screen(text, text), clickedPart: "b" });
    expect(question.label).toBe("b)");
    expect(question.groupLabels).toEqual(["a)", "b)", "c)", "d)"]);
    // Only a) starts a line, the others don't.
    const half = text.replace(" a) Indique", "\na) Indique");
    expect(examQuestionFromScreen({ ...screen(half, half), clickedPart: "b" }).label).toBe("b)");
    expect(examQuestionFromScreen({ ...screen(half, half), clickedPart: "a" }).groupLabels).toHaveLength(4);
    // On the statement, as before; and options in one line are still options.
    expect(examQuestionFromScreen({ ...screen(text, text), clickedPart: null }).groupLabels).toEqual(["Q"]);
    const options = "3. Qual das seguintes é a aceleração? a) 2 m/s² b) 3 m/s² c) 4 m/s² d) 5 m/s²";
    expect(examQuestionFromScreen({ ...screen(options, ""), clickedPart: "b" }).label).toBe("3");
  });

  it("never takes an answer option for a part", () => {
    const text = "3. Qual das seguintes é a aceleração do corpo?\na) 2 m/s²\nb) 3 m/s²\nc) 4 m/s²\nd) 5 m/s²";
    const question = examQuestionFromScreen({ ...screen(text, "b) 3 m/s²"), clickedPart: "b" });
    expect(question.label).toBe("3");
    expect(question.groupLabels).toEqual(["3"]);
    // Short parts to work out are still parts.
    const sums = "4. Calcule:\na) 2 + 3\nb) 5 × 4\nc) 7 − 1";
    expect(examQuestionFromScreen({ ...screen(sums, ""), clickedPart: "b" }).label).toBe("b)");
  });

  it("keeps a matching or a fill-in question whole", () => {
    const match = "1.4. Associe cada isótopo da Coluna I a uma característica da Coluna II.\n(a) 16O\n(b) 17O\n(c) 18O";
    expect(examQuestionFromScreen({ ...screen(match, "(b) 17O"), clickedPart: "b" }).label).toBe("1.4");
  });
});

describe("the clicked part alone in the picture (Calculus 4 ii), live test 2026-12-31)", () => {
  const line = (text: string, x: number, y: number) => ({ text, rect: { x, y, width: 300, height: 20 } });
  const frame = { x: 100, y: 100, width: 600, height: 200 };
  const calculus = [
    line("4. Seja g diferenciável", 100, 110),
    line("G(x) = ∫ g(t)dt", 250, 150),
    line("i) Justifique que G", 143, 200),
    line("ii) Determine o polinómio", 139, 230),
    line("função G.", 162, 255),
  ];

  it("keeps the statement and the part, without its sisters", () => {
    expect(partStrips(calculus, frame, "ii)")).toEqual([
      { from: 0, to: 0.425 },
      { from: 0.625, to: 1 },
    ]);
    expect(partStrips(calculus, frame, "i)")).toEqual([{ from: 0, to: 0.625 }]);
  });

  it("shows everything when the lines don't say it plainly", () => {
    expect(partStrips(calculus, frame, "4")).toBeNull();
    expect(partStrips([...calculus, line("Nota: use g(0) = 1.", 100, 285)], frame, "i)")).toBeNull();
    expect(partStrips(calculus.slice(0, 3), frame, "i)")).toBeNull();
    const gap = [line("a) Um", 140, 150), line("c) Três", 140, 200)];
    expect(partStrips(gap, frame, "a)")).toBeNull();
  });
});
