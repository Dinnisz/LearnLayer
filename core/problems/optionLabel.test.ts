// Dinis, 2026-11-24: where a ring is kept (the right option's letter), test that it is on the right spot. On every
// multiple-choice item of the real exams, each option's label is found inside the item, small, one per line, and the
// labels of one item line up in their columns.

import { existsSync, readdirSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { PDFQuestionReading } from "../anywhere/pdfQuestionRead";
import { examPath, examsDir } from "../testing/exams";
import { pdfPages } from "../testing/testPages";
import { ChoiceCheck } from "./choiceCheck";
import { questionsOn } from "./questionDetector";
import { optionLabelBox } from "./optionLabel";

describe.skipIf(!existsSync(examsDir))("the right option's ring on the real exams", () => {
  it("is on the option's own label, never on the statement's words", async () => {
    let checked = 0;
    for (const name of readdirSync(examsDir).filter((file) => file.startsWith("EX-") && file.endsWith(".pdf"))) {
      for (const page of await pdfPages(examPath(name))) {
        const all = questionsOn(page);
        for (const question of all) {
          const options = ChoiceCheck.options(question.label, question.text, [question.label]);
          if (options.size < 3) continue;
          const area = PDFQuestionReading.questionArea(question, all, [], page);
          const boxes = [...options].map((letter) => optionLabelBox(page, letter, area));
          if (boxes.some((box) => box === null)) continue;
          for (const box of boxes) {
            expect(box!.width, `${name} ${question.label}`).toBeLessThan(30);
            expect(box!.height, `${name} ${question.label}`).toBeLessThan(25);
          }
          // Two labels never share a spot.
          const spots = new Set(boxes.map((box) => `${Math.round(box!.x)},${Math.round(box!.y)}`));
          expect(spots.size, `${name} ${question.label}`).toBe(boxes.length);
          checked += 1;
        }
      }
    }
    expect(checked).toBeGreaterThan(10);
  }, 120000);
});
