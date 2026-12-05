// Port of boldMarksAreSetBoldNotShown and aPipeTableIsRowsOfCellsWithNoPipesOrRules (the markup half;
// LearnLayerTests/QuestionTranscriptionTests.swift @ ref 2026-11-04).

import { describe, expect, it } from "vitest";
import { markup } from "./markup";

describe("the model's Markdown is never shown as marks", () => {
  it("bold marks are set bold, not shown", () => {
    const found = markup("Recorrendo **ao método dos nós**, com **três** equações e $x**2$ ____.");
    expect(found.text).toBe("Recorrendo ao método dos nós, com três equações e $x**2$ ____.");
    expect(found.bold.map(([start, end]) => found.text.slice(start, end))).toEqual(["ao método dos nós", "três"]);
    expect(found.hasTable).toBe(false);
    expect(markup("Use **os sentidos das correntes definidos na figura.**").text).not.toContain("*");
  });

  it("a pipe table is rows of cells with no pipes or rules", () => {
    const found = markup("Cotações:\n| Problema | 5 a) | 6 |\n| --- | :---: | --- |\n| Cotação | 1,5 | 3 |");
    expect(found.hasTable).toBe(true);
    expect(found.text).toBe("Cotações:\nProblema\t5 a)\t6\nCotação\t1,5\t3");
    const bare = markup("| Problema | 5 a) |\n|---|---|\n| Cotação | 1,5 |");
    expect(bare.text).not.toContain("|");
    expect(bare.text).not.toContain("---");
  });
});

describe("italic marks and the compulsory item's star (Mac report D, point 5)", () => {
  it("sets *…* and _…_ in italic, never shown", () => {
    const found = markup("2. Relacione *Memorial do Convento* com _O Ano da Morte de Ricardo Reis_.");
    expect(found.text).toBe("2. Relacione Memorial do Convento com O Ano da Morte de Ricardo Reis.");
    expect(found.italic.map(([start, end]) => found.text.slice(start, end))).toEqual([
      "Memorial do Convento",
      "O Ano da Morte de Ricardo Reis",
    ]);
  });

  it("drops a star read before an item's number", () => {
    expect(markup("* 2. Explique.").text).toBe("2. Explique.");
    expect(markup("✱ 1.1. Calcule.").text).toBe("1.1. Calcule.");
  });

  it("leaves products, names and maths alone", () => {
    for (const source of ["2 * 3 = 6", "snake_case_name", "$a*b*c$", "x*y*z", "Calcule f(x)."])
      expect(markup(source).text, source).toBe(source);
  });
});
