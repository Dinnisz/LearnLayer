// Dinis, 2026-12-07 (Chemistry test 2): an Option-click on the top of the letters of «(b) Explain why…» opened (a). The
// snap for a click just above a label looked under the label, so the top of the next line's words was the part above.
// Every point on a line's words opens that line's question.

import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import { linesOf } from "../pdf/page";
import { pdfPages } from "../testing/testPages";
import { PDFQuestionReading } from "./pdfQuestionRead";

const chemistry = fileURLToPath(new URL("../../../fixtures/test-pdfs/chemistry-bonding.pdf", import.meta.url));

describe("a click on tightly set parts", () => {
  it("opens the part whose words it falls on, from their top to their bottom", async () => {
    const [page] = await pdfPages(chemistry);
    const lines = linesOf(page!, 0, page!.text.length);
    const expected: [string, string][] = [
      ["Ammonia", "1"],
      ["(a)", "1(a)"],
      ["(b)", "1(b)"],
      ["of 109.5", "1(b)"],
    ];
    for (const [start, label] of expected) {
      const line = lines.find((found) => found.text.trim().startsWith(start))!.bounds;
      for (let y = line.y + 1; y <= line.y + line.height - 1; y += 1) {
        for (const x of [line.x + 4, line.x + line.width / 2, line.x + line.width - 4]) {
          expect(PDFQuestionReading.question({ x, y }, page!)?.label, `${start} at ${x}, ${y}`).toBe(label);
        }
      }
    }
  });
});
