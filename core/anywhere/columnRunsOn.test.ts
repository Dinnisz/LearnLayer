// Review of 2026-11-23, B21: English 2026, item 1 (a matching item): column B's options (6) and (7) run past the end
// of column A, and the question's crop and text stopped at (5).

import { existsSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { questionsOn } from "../problems/questionDetector";
import { pdfPages } from "../testing/testPages";
import { PDFQuestionReading } from "./pdfQuestionRead";
import { examPath } from "../testing/exams";

const exam = examPath("EX-Ing550-F1-2026_net.pdf");

describe.skipIf(!existsSync(exam))("a matching item whose second column is longer", () => {
  it("keeps every option", async () => {
    const page = (await pdfPages(exam))[4]!;
    const item = questionsOn(page).find((found) => found.label === "A.1")!;
    const read = PDFQuestionReading.make(item, page, {
      page,
      pageUnitsPerPoint: 1,
      tx: 0,
      ty: 842,
      residual: 0,
      anchors: 3,
    })!;
    expect(read.exam.text).toContain("(6) My friends find my hobby amazing.");
    expect(read.exam.text).toContain("(7) My hobby can be challenging for some people.");
    expect(read.exam.text).not.toContain("Página");
  });
});
