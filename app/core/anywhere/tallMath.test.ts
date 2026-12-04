// Review of 2026-11-23, an ODE exercise (the Dinis's captures at 12:46): «(a) … para a matriz A = (3×3)» and «(b) …
// do sistema dx\u20D7/dt = Ax\u20D7». The crop of (a) ended at its label's line and cut the matrix's first row (the student saw
// a 2×3 matrix); the crop of (b) cut the arrow over x (read as ẋ); and «−8π», alone half a page down, was shown with
// the question. Drawn here with the same geometry: a text layer, rows and arrows where TeX puts them.

import { describe, expect, it } from "vitest";
import { pageFromLines, Rects, sansAdvance } from "../pdf/page";
import { PDFQuestionReading } from "./pdfQuestionRead";

const line = (text: string, x: number, baseline: number, fontSize = 11) => ({
  text,
  x,
  baseline,
  fontSize,
  advance: sansAdvance,
});

const page = pageFromLines([
  line("(1)", 60, 700),
  line("(a)", 90, 700),
  line("(7,0 val.) Determine a exponencial e", 115, 700),
  line("At", 318, 705, 7),
  line("para a matriz A =", 332, 700),
  line("0    0   -1", 440, 713),
  line("0    0    0", 440, 700),
  line("0    1    1", 440, 687),
  line("(", 428, 688, 30),
  line(")", 492, 688, 30),
  line("(b)", 90, 655),
  line("(2,0 val.) Determine, caso exista, uma solucao nao nula do sistema", 115, 655),
  line("->", 433, 670, 7),
  line("dx", 430, 662),
  line("dt", 430, 648),
  line("= Ax", 447, 655),
  line("->", 471, 663, 7),
  line("que verifique lim x(t) = 0.", 115, 636),
  line("-8p", 480, 560),
  line("(2) Considere a funcao f(x) = x^2 definida em R. Determine f'(1).", 60, 470),
]);

const read = (x: number, y: number) => {
  const question = PDFQuestionReading.question({ x, y }, page)!;
  return PDFQuestionReading.make(question, page, {
    page,
    pageUnitsPerPoint: 1,
    tx: 0,
    ty: 842,
    residual: 0,
    anchors: 3,
  })!;
};

describe("a part with tall maths on its line", () => {
  it("keeps the matrix's three rows, and not the next part's arrow", () => {
    const a = read(200, 703);
    expect(a.exam.label).toBe("(a)");
    expect(a.exam.text).toContain("0    0   -1");
    expect(a.exam.text).toContain("0    1    1");
    expect(a.exam.text).not.toContain("->");
    expect(Rects.maxY(a.regions[0]!)).toBeGreaterThan(713 + 8);
  });

  it("keeps the arrow over its vector, and leaves out a stray fragment far under it", () => {
    const b = read(200, 639);
    expect(b.exam.label).toBe("(b)");
    expect(b.exam.text.match(/->/g)?.length).toBe(2);
    expect(b.exam.text).not.toContain("-8p");
    expect(Rects.minY(b.area)).toBeGreaterThan(600);
  });
});
