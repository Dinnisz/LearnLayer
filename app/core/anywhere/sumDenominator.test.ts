// Dinis, 2026-12-19 (CDI I, 1.º teste, opened in Preview): question 2's display formula «Σ_{k=1}^n (k/2) = n(n+1)/4,
// n ∈ N» was cut in half on the stage. Its denominators «2» and «4» are the lowest numbers in the area, and were taken
// for the page's footer, though the sum's «k=1» and the «, n ∈ N.» stand on the same row. Drawn here with the text
// layer's geometry for that page.

import { describe, expect, it } from "vitest";
import { pageFromLines, Rects, sansAdvance } from "../pdf/page";
import { PDFQuestionReading } from "./pdfQuestionRead";

const line = (text: string, x: number, baseline: number, fontSize = 10) => ({
  text,
  x,
  baseline,
  fontSize,
  advance: sansAdvance,
});

const page = pageFromLines([
  line("1. Considere os seguintes conjuntos:", 85, 640),
  line("Mostre que A = [-3, 1]. Indique o supremo e o infimo de A.", 96, 600),
  line("2. Usando o princípio de indução matemática, demonstre a seguinte afirmação:", 85, 529),
  line("n∑", 227, 500),
  line("k=1", 228, 475),
  line("(", 246, 505),
  line("k", 256, 497),
  line("2", 256, 481),
  line(")", 264, 505),
  line("=", 276, 489),
  line("n(n + 1)", 289, 497),
  line("4", 308, 481),
  line(", n ∈ N.", 336, 489),
  line("3. Considere a função f : R \\ {0} → R definida por", 85, 452),
  line("f(x) = arcsen(x/(1+x^2)) se x < 0", 180, 420),
]);

describe("a sum with fractions on its row", () => {
  it("keeps the whole formula, down to the sum's lower index, and not the next question", () => {
    const question = PDFQuestionReading.question({ x: 200, y: 532 }, page)!;
    expect(question.label).toBe("2");
    const read = PDFQuestionReading.make(question, page, {
      page,
      pageUnitsPerPoint: 1,
      tx: 0,
      ty: 842,
      residual: 0,
      anchors: 3,
    })!;
    expect(read.exam.text).toContain("k=1");
    expect(read.exam.text).toContain("4");
    expect(read.exam.text).toContain("n ∈ N");
    expect(read.exam.text).not.toContain("Considere a função");
    const area = read.regions[0]!;
    expect(Rects.minY(area)).toBeLessThan(475);
    expect(Rects.minY(area)).toBeGreaterThan(455);
  });
});
