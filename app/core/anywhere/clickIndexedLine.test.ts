// Overnight test of 2026-12-12, case 02b: an Alt-click on «2. Calcula lim x→0 sin(3x)/x» (one line, made tall by the
// limit's index) opened and solved question 3. The tall line was taken for maths rising over 3's label, so 3's area
// covered 2's line. The page is the test's own (fixtures/test-pdfs/teste-noturno).

import { describe, expect, it } from "vitest";
import { questionsOn } from "../problems/questionDetector";
import { pdfPages } from "../testing/testPages";
import { PDFQuestionReading } from "./pdfQuestionRead";

const pdf = "../fixtures/test-pdfs/teste-noturno/02-teste-mat12-derivadas-cotacoes.pdf";

describe("a one-line question made tall by an index", () => {
  it("is the question a click on its line opens, not the one under it", async () => {
    const page = (await pdfPages(pdf))[0]!;
    const all = questionsOn(page);
    const two = all.find((question) => question.label === "2")!;
    const box = two.labelBounds;
    for (const dy of [0.2, 0.5, 0.9]) {
      const y = box.y + box.height * dy;
      expect(PDFQuestionReading.question({ x: box.x + 30, y }, page)?.label, `${dy}`).toBe("2");
      // On the limit itself, right of the label.
      expect(PDFQuestionReading.question({ x: box.x + 100, y }, page)?.label, `${dy}, on the limit`).toBe("2");
    }
    // Every area holds its own label's line, never only the space over it.
    for (const question of all) {
      const area = PDFQuestionReading.questionArea(question, all, [], page);
      expect(area.y, question.label).toBeLessThan(question.labelBounds.y + question.labelBounds.height / 2);
    }
    // Question 3 is still 3.
    const three = all.find((question) => question.label === "3")!;
    expect(PDFQuestionReading.question({ x: three.labelBounds.x + 80, y: three.labelBounds.y + 4 }, page)?.label).toBe(
      "3",
    );
  });
});
