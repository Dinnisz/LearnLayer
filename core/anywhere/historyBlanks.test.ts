// Review of 2026-11-23, B22: History A 2026 II.1, a text with blanks (a)–(d) and a table of options under it. The blanks
// and the table's headings were taken for parts beside the item, its area was cut to a sliver 62 pt wide, and its text
// lost the options; the answer read «(a) -- (3)» with no words.

import { existsSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { matchingAnswerText, matchingPairs, optionColumns } from "../problems/matchingAnswer";
import { questionsOn } from "../problems/questionDetector";
import { pdfPages } from "../testing/testPages";
import { PDFQuestionReading } from "./pdfQuestionRead";
import { examPath } from "../testing/exams";

const exam = examPath("EX-HistA623-F1-2026-V1_NET.pdf");

describe.skipIf(!existsSync(exam))("a text with blanks and a table of options", () => {
  it("is read across the page, options and all, and its answer gets the options' words", async () => {
    const page = (await pdfPages(exam))[5]!;
    const item = questionsOn(page).find((found) => found.label === "II.1")!;
    const read = PDFQuestionReading.make(item, page, {
      page,
      pageUnitsPerPoint: 1,
      tx: 0,
      ty: 842,
      residual: 0,
      anchors: 3,
    })!;
    expect(read.area.width).toBeGreaterThan(400);
    expect(read.exam.text).toContain("(3) mortalidade");
    expect(read.exam.text).toContain("(3) comerciais");

    const pairs = matchingPairs("(a) -- (3); (b) -- (2); (c) -- (3); (d) -- (1)")!;
    const columns = optionColumns(read.exam.text, ["a", "b", "c", "d"])!;
    expect(matchingAnswerText(pairs, columns)).toBe(
      "(a) 3, mortalidade; (b) 2, explosão demográfica; (c) 3, êxodo rural; (d) 1, urbanas",
    );
  });
});
