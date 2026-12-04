// Review of 2026-11-23, C3: MatA 2026 12 (the savings account) has a centred formula with powers in it. The powers
// («1», «25») were taken for a page footer, the question's area ended at the formula, and a click anywhere under it
// found no question: the screen reading then read half of it, and the model gave 1,483 % instead of 1,375 %.

import { existsSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { linesOf, Rects } from "../pdf/page";
import { questionsOn } from "../problems/questionDetector";
import { pdfPages } from "../testing/testPages";
import { PDFQuestionReading } from "./pdfQuestionRead";
import { examPath } from "../testing/exams";

const exam = examPath("EX-MatA635-F1-2026_net.pdf");

describe.skipIf(!existsSync(exam))("a question with a centred formula", () => {
  it("is read whole from any point of its body", async () => {
    const page = (await pdfPages(exam))[9]!;
    const twelve = questionsOn(page).find((found) => found.label === "12")!;
    // Down to the «13.» printed alone over the next item's box, where the next question starts.
    const thirteen = linesOf(page, 0, page.text.length).find((line) => line.text.trim() === "13.")!;
    const body = twelve.labelBounds.y - Rects.maxY(thirteen.bounds) - 4;
    expect(body).toBeGreaterThan(300);
    for (let below = 0; below <= body; below += 20) {
      const found = PDFQuestionReading.question(
        { x: twelve.labelBounds.x + 150, y: twelve.labelBounds.y - below },
        page,
      );
      expect(found?.label, `${below} pt under «12.»`).toBe("12");
      expect(found!.text).toContain("Determine");
    }
  });
});

describe.skipIf(!existsSync(exam))("a question followed by a number alone on its line", () => {
  it("ends above it (live test 2026-11-23: 12's crop took «13.» and its box)", async () => {
    const page = (await pdfPages(exam))[9]!;
    const twelve = questionsOn(page).find((found) => found.label === "12")!;
    const found = PDFQuestionReading.question({ x: twelve.labelBounds.x + 150, y: twelve.labelBounds.y - 200 }, page)!;
    const read = PDFQuestionReading.make(found, page, {
      page,
      pageUnitsPerPoint: 1,
      tx: 0,
      ty: 842,
      residual: 0,
      anchors: 3,
    })!;
    expect(read.exam.text).toContain("assinale o(s) ponto(s) relevante(s)");
    expect(read.exam.text).not.toContain("Responda apenas a um dos itens");
  });
});
