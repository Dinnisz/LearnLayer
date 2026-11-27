// The IAVE's MathMagic glyphs read as the characters the page draws (Codex report, P5).

import { describe, expect, it } from "vitest";
import { mayHaveMathFonts, withMathFontGlyphs } from "./mathFontGlyphs";
import { pageTextFromRuns, type TextContentItem } from "./pdfjsText";

const run = (str: string, x: number, fontName: string, y = 393, hasEOL = false) => ({
  str,
  transform: [12, 0, 0, 12, x, y],
  width: 6 * str.length,
  height: 12,
  hasEOL,
  fontName,
});

// Matemática A 635, 2026, item 2.2, in the order pdf.js gives its runs.
const item22: TextContentItem[] = [
  run("2.2. Estude, no intervalo", 71, "text"),
  run(", 3", 211, "text"),
  run("3", 201, "etc"),
  run("-", 193, "symbol"),
  run("6", 223, "variableB"),
  run("@", 188, "variableB"),
  run(", a função f", 230, "text", 393, true),
];
const fonts: Record<string, string> = {
  text: "BIYQAM+ArialMT",
  etc: "PGVROK+MMEtc",
  symbol: "LFWYKS+SymbolMT",
  variableB: "PGVROK+MMVariableB",
};

describe("MathMagic glyphs (Codex report, P5)", () => {
  it("reads «@ - 3, 3 6» as ]−∞, 3[, in order across the line", () => {
    expect(mayHaveMathFonts(item22)).toBe(true);
    const items = withMathFontGlyphs(item22, (name) => fonts[name] ?? null);
    const page = pageTextFromRuns(items, {
      index: 0,
      mediaBox: { x: 0, y: 0, width: 595, height: 842 },
      page: () => null,
      pageCount: () => 1,
    });
    expect(page.text.replace(/\s+/g, "")).toBe("2.2.Estude,nointervalo]-∞,3[,afunçãof");
    expect(page.text.split("\n")).toHaveLength(1);
  });

  it("leaves a line with none of these fonts as the stream gives it", () => {
    const plain = [run("b", 100, "text"), run("a", 50, "text")];
    expect(
      withMathFontGlyphs(plain, (name) => fonts[name] ?? null).map((item) => (item as { str: string }).str),
    ).toEqual(["b", "a"]);
  });

  it("reads brackets, relations and ℝ: «]0, 6, 4g», «x#3», «k ! R»", () => {
    const names: Record<string, string> = { a: "FESJEE+MMVariableA", r: "PGVROK+MMRelation", f: "MMaFermat-Regular" };
    const items = withMathFontGlyphs(
      [run("]", 10, "a"), run("0, 6, 4", 16, "text"), run("g", 60, "a"), run("#", 80, "r"), run("R", 90, "f")],
      (name) => names[name] ?? null,
    );
    expect(items.map((item) => (item as { str: string }).str).join("")).toBe("(0, 6, 4)≤ℝ");
  });
});
