// Port of LearnLayerTests/AnswerTextLayoutTests.swift @ ref 2026-11-04: a written answer in LaTeX rows reads as words,
// with no "text" left from \text{…}, and ∞, π and exponents kept. The sign table's cells are in SignTableView's own
// test (ui/figures).

import { describe, expect, it } from "vitest";
import { latexToUnicode, undoubledCommands } from "../math/latexText";
import { AnswerLines, AnswerTextLayout, answerLineHasWords, type AnswerPiece } from "./answerTextLayout";

const proseLines = (pieces: AnswerPiece[]) => pieces.filter((piece) => piece.kind === "prose").map((p) => p.line);
const latexLines = (pieces: AnswerPiece[]) => pieces.filter((piece) => piece.kind === "latex").map((p) => p.line);
/** "text" only as the \text command a typeset line still draws. */
const hasTextLeftover = (line: string) => /(?<!\\)text/u.test(line);
const laidOut = (latex: string) => AnswerLines.clauses(latex).flatMap((clause) => AnswerTextLayout.pieces(clause));

describe("a written answer laid out in lines", () => {
  it("word rows are written out", () => {
    const pieces = laidOut(
      String.raw`\text{(i) Não}\\ \text{(iii) Mínimo local em } x=-1\text{, não monótona}\\ \text{(iv) } 0 \text{ e } +\infty`,
    );
    expect(proseLines(pieces)).toEqual(["(i) Não", "(iii) Mínimo local em x = −1, não monótona", "(iv) 0 e +∞"]);
    expect(latexLines(pieces)).toEqual([]);
    expect(proseLines(pieces).some(hasTextLeftover)).toBe(false);
  });

  it("an exponent row stays typeset", () => {
    const pieces = laidOut(String.raw`\text{(i) Não}\\ \text{(iv) } 0 \text{ e } e^{1/2}`);
    expect(proseLines(pieces)).toEqual(["(i) Não"]);
    const typeset = latexLines(pieces);
    expect(typeset).toHaveLength(1);
    expect(typeset[0]).toContain("e^{1/2}");
    expect(typeset.some(hasTextLeftover)).toBe(false);
  });

  it("double-escaped commands are commands", () => {
    // The model escaped every backslash twice: `\\text` is \text, not a line break.
    const pieces = AnswerTextLayout.pieces(String.raw`\\text{(i) Não}\\\\ \\text{(iv) } 0 \\text{ e } +\\infty`);
    expect(proseLines(pieces)).toEqual(["(i) Não", "(iv) 0 e +∞"]);
    expect(latexToUnicode(String.raw`\\text{(i) Não}`)).not.toContain("text");
    expect(latexToUnicode(String.raw`0 \\text{ e } +\\infty`)).toBe("0 e +∞");
  });

  it("quad-separated parts get one line each", () => {
    // Parts joined by "; \quad" instead of "\\", with ";" also inside \text{…}.
    const latex = String.raw`\text{(i) Não;} \quad \text{(ii) Sim, } f'(x) = \frac{1-x^2}{(1+x^2)\sqrt{x^4+x^2+1}}; \quad \text{(iii) Mínimo local em } x=-1, \text{ não monótona;} \quad \text{(iv) } 0 \text{ e } e`;
    const clauses = AnswerLines.clauses(latex);
    expect(clauses).toHaveLength(4);
    const pieces = clauses.flatMap((clause) => AnswerTextLayout.pieces(clause));
    expect(pieces).toHaveLength(4);
    expect(pieces[0]).toEqual({ kind: "prose", line: "(i) Não" });
    expect(pieces[3]).toEqual({ kind: "prose", line: "(iv) 0 e e" });
    expect(proseLines(pieces)).toEqual(["(i) Não", "(iii) Mínimo local em x = −1, não monótona", "(iv) 0 e e"]);
    const typeset = latexLines(pieces);
    expect(typeset).toHaveLength(1);
    expect(typeset[0]!.startsWith(String.raw`\text{(ii) Sim, }`)).toBe(true);
    expect(typeset[0]).toContain(String.raw`\frac{1-x^2}{(1+x^2)\sqrt{x^4+x^2+1}}`);
    expect(typeset.some((line) => line.includes(String.raw`\quad`))).toBe(false);
    expect(proseLines(pieces).some(hasTextLeftover)).toBe(false);
    expect(proseLines(pieces).every((line) => AnswerTextLayout.isProseLine(line))).toBe(true);
  });

  it("a semicolon inside text does not split a typeset line", () => {
    expect(AnswerTextLayout.pieces(String.raw`\text{(a) Sim;} \ f(x) = x^2`)).toEqual([
      { kind: "latex", line: String.raw`\text{(a) Sim;} \ f(x) = x^2` },
    ]);
  });

  it("real line breaks stay line breaks", () => {
    expect(undoubledCommands(String.raw`a\\ b`)).toBe(String.raw`a\\ b`);
    expect(undoubledCommands(String.raw`a\\\text{b}`)).toBe(String.raw`a\\\text{b}`);
    expect(undoubledCommands(String.raw`\\pi`)).toBe(String.raw`\pi`);
  });

  it("plain answers split at semicolons, arrows and a part label after a closing bracket", () => {
    expect(AnswerTextLayout.pieces("(a) f(3) (b) 5; x > 2 ⇒ y")).toEqual([
      { kind: "prose", line: "(a) f(3)" },
      { kind: "prose", line: "(b) 5" },
      { kind: "prose", line: "x > 2" },
      { kind: "prose", line: "y" },
    ]);
    expect(AnswerTextLayout.pieces("  ")).toEqual([]);
    expect(AnswerLines.clauses("[0,3]")).toEqual(["[0,3]"]);
  });
});

describe("a short sentence with maths in it", () => {
  it("is shown as a sentence, not in the maths' italic", () => {
    for (const line of [
      "I é falsa: f′ só muda de sinal em x = −1 e x = 0",
      "II é falsa: f′ é crescente em [3, +∞[, logo a concavidade é para cima",
      "The function is not continuous at x = 3",
    ])
      expect(AnswerTextLayout.isProseLine(line), line).toBe(true);
  });

  it("leaves a result written like maths as maths", () => {
    for (const line of ["x = −1 ou x = 0", "f(3) = −9/2", "arcsen x + arccos x = π/2", "lim f(x) = 1/6"])
      expect(AnswerTextLayout.isProseLine(line), line).toBe(false);
  });
});

describe("an answer written as LaTeX with no command in it", () => {
  it("is typeset, so its powers are not shown as carets", () => {
    expect(laidOut("(x-3)^2+y^2+z^2=45")).toEqual([{ kind: "latex", line: "(x-3)^2+y^2+z^2=45" }]);
    expect(proseLines(laidOut("x = 3 ou x = -1"))).toEqual(["x = 3 ou x = -1"]);
  });
});

describe("a plain answer that is one formula", () => {
  it("is typeset, so its minus is a minus and its letters are the maths' italic", () => {
    expect(laidOut("x + 3y - 33 = 0")).toEqual([{ kind: "latex", line: "x + 3y - 33 = 0" }]);
    expect(laidOut("f(3) = −9/2")).toEqual([{ kind: "latex", line: "f(3) = -9/2" }]);
  });

  it("keeps words, a part label and a lone value as text", () => {
    for (const text of ["x = 3 ou x = -1", "(B) x + 3y - 33 = 0", "12", "The answer is x = 3"])
      expect(
        laidOut(text).map((piece) => piece.kind),
        text,
      ).not.toContain("latex");
  });
});

describe("an answer's line with words in it (review of 2026-11-23, B4)", () => {
  it("is set as text, its maths composed", () => {
    expect(answerLineHasWords("decrescente em ]−∞,0]")).toBe(true);
    expect(answerLineHasWords("f decrescente em ]−∞,0]")).toBe(true);
    expect(answerLineHasWords("x = 2")).toBe(false);
    expect(answerLineHasWords("4 − e³")).toBe(false);
  });
});

describe("an arrow alone on a line of an answer (live test 2026-11-24, MatA 12)", () => {
  it("leads the line after it", () => {
    const pieces = AnswerLines.clauses(String.raw`C(j) = 15000 \quad \Rightarrow \quad j \approx 1{,}375\,\%`);
    expect(pieces.some((piece) => piece.trim() === String.raw`\Rightarrow`)).toBe(false);
  });
});

describe("an arrow piece of an answer (live test 2026-11-24, MatA 12)", () => {
  it("is never a line of its own", () => {
    const latex = String.raw`500\left(1+\frac{100}{j}\right)=15000\;\Rightarrow\; j\approx 1{,}375\,\%`;
    const pieces = AnswerLines.clauses(latex).flatMap((clause) => AnswerTextLayout.pieces(clause));
    expect(
      pieces.some(
        (piece) =>
          piece.line
            .split(String.raw`\;`)
            .join("")
            .trim() === String.raw`\Rightarrow`,
      ),
    ).toBe(false);
    expect(pieces.some((piece) => piece.line.includes(String.raw`\Rightarrow`))).toBe(true);
  });

  it("is never cut at the «;» of a «\\;» space (the real MatA 2026 12 answer)", () => {
    const latex = String.raw`500\left(1+\frac{100}{j}\right)\left(\left(1+\frac{j}{100}\right)^{25}-1\right)=15000\;\Rightarrow\; j\approx 1{,}375\,\%`;
    // «\;» split it into «…=15000\», «\Rightarrow\» and «j ≈ 1,375 %»: the arrow alone on a line.
    expect(AnswerLines.clauses(latex)).toEqual([latex]);
    const pieces = AnswerLines.clauses(latex).flatMap((clause) => AnswerTextLayout.pieces(clause));
    for (const piece of pieces) expect(piece.line, piece.line).not.toMatch(/(?<!\\)\\$/u);
    // A real semicolon still ends a clause, and «\\;» is a line break then one.
    expect(AnswerLines.clauses(String.raw`x = 1; y = 2`)).toEqual(["x = 1", "y = 2"]);
    expect(AnswerLines.clauses(String.raw`x = 1\\; y = 2`)).toHaveLength(2);
  });
});

describe("an arrow inside a formula", () => {
  const whole = (latex: string) =>
    AnswerLines.clauses(latex)
      .flatMap((clause) => AnswerTextLayout.pieces(clause))
      .map((piece) => piece.line)
      .join("\n");

  it("stays: an implication, a reaction, a limit (Filosofia 714, question 3, live test 2026-12-30)", () => {
    const logic = whole(String.raw`\text{(A) } P, P \to (Q \land \neg R) \therefore \neg R`);
    expect(logic).toMatch(/\\to|→/u);
    expect(whole(String.raw`2\,H_2 + O_2 \to 2\,H_2O`)).toMatch(/\\to|→/u);
    expect(whole(String.raw`P \Rightarrow (Q \lor R)`)).toMatch(/\\Rightarrow|⇒/u);
  });

  it("still breaks the lines of a calculation at «⇒»", () => {
    const lines = AnswerLines.clauses(String.raw`2x = 6 \Rightarrow x = 3`)
      .flatMap((clause) => AnswerTextLayout.pieces(clause))
      .map((piece) => piece.line);
    expect(lines).toHaveLength(2);
  });
});
