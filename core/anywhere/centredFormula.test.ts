// Review of 2026-11-23, C3: MatA 2026 12 (the savings account) has a centred formula with powers in it. The powers
// («1», «25») were taken for a page footer, the question's area ended at the formula, and a click anywhere under it
// found no question: the screen reading then read half of it, and the model gave 1,483 % instead of 1,375 %.

import { existsSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { questionsOn } from "../problems/questionDetector";
import { pdfPages } from "../testing/testPages";
import { PDFQuestionReading } from "./pdfQuestionRead";

const exam = "exames/EX-MatA635-F1-2026_net.pdf";

describe.skipIf(!existsSync(exam))("a question with a centred formula", () => {
  it("is read whole from any point of its body", async () => {
    const page = (await pdfPages(exam))[9]!;
    const twelve = questionsOn(page).find((found) => found.label === "12")!;
    for (let below = 0; below <= 480; below += 20) {
      const found = PDFQuestionReading.question(
        { x: twelve.labelBounds.x + 150, y: twelve.labelBounds.y - below },
        page,
      );
      expect(found?.label, `${below} pt under «12.»`).toBe("12");
      expect(found!.text).toContain("Determine");
    }
  });
});
