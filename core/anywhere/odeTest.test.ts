// Review of 2026-11-23, the ODE test (CDI3, 2.º teste 2025/26, in exames/ as CDI3-2teste-2025-26.pdf): «(1) (a) …
// para a matriz A = (3×3)» and «(b) … dx\u20D7/dt = Ax\u20D7». A click on (a) opened the group, (a) and (b); the matrix lost its
// first row; the arrow over x was cut; and «e^{−sπ}» of question (2) showed as a stray «−8π».

import { existsSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { Rects } from "../pdf/page";
import { pdfPages } from "../testing/testPages";
import { PDFQuestionReading, readerQuestion } from "./pdfQuestionRead";
import { questionsOn } from "../problems/questionDetector";
import { examPath } from "../testing/exams";

const exam = examPath("CDI3-2teste-2025-26.pdf");

const read = async (x: number, y: number) => {
  const page = (await pdfPages(exam))[0]!;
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

describe.skipIf(!existsSync(exam))("the ODE test's question 1", () => {
  it("opens (a) alone for a click on (a), its matrix whole", async () => {
    for (const [x, y] of [
      [250, 533],
      [450, 520],
    ]) {
      const a = await read(x, y);
      expect(a.exam.label).toBe("1(a)");
      expect(a.exam.text).toContain("0 0 −1");
      expect(a.exam.text).toContain("0 1 1");
      expect(a.exam.text).not.toContain("(b)");
      // The bracket's top piece, over the first row.
      expect(Rects.maxY(a.regions[0]!)).toBeGreaterThanOrEqual(564);
    }
  });

  it("keeps the arrow over x in (b), and nothing of question (2)", async () => {
    const b = await read(170, 460);
    expect(b.exam.label).toBe("1(b)");
    const part = b.regions[b.regions.length - 1]!;
    expect(Rects.maxY(part)).toBeGreaterThanOrEqual(496);
    expect(Rects.minY(part)).toBeGreaterThan(377);
    expect(b.exam.text).not.toContain("−sπ");
  });
});

describe.skipIf(!existsSync(exam))("the ODE test in LearnLayer's own reader", () => {
  it("opens (a) alone from a click on «(1)», its matrix whole", async () => {
    const page = (await pdfPages(exam))[0]!;
    const found = questionsOn(page).find((question) => question.label === "1")!;
    const point = { x: found.labelBounds.x + 4, y: found.labelBounds.y + 4 };
    const opened = readerQuestion(found, point, page);
    expect(opened.label).toBe("1(a)");
    expect(opened.text).toContain("0 0 −1");
    expect(opened.text).not.toContain("(b)");
  });
});
