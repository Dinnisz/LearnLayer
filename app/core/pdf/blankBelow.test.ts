// Dinis, 2026-12-08, «Try It - Reading a Velocity Graph.pdf»: the stage showed the graph cut at its time axis (the axis
// numbers under it were taken for the page's footer). Its area now runs down past them, and the blank paper under the
// graph is left out, so the crop is the question and its whole graph.

import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import { questionsOn } from "../problems/questionDetector";
import { PDFQuestionReading } from "../anywhere/pdfQuestionRead";
import { greyRegionOfPdf } from "../testing/renderRegion";
import { pdfPages } from "../testing/testPages";
import { withoutBlankBelow } from "./blankBelow";
import { linesOf, Rects } from "./page";

const velocity = fileURLToPath(new URL("../../../fixtures/test-pdfs/velocity-graph.pdf", import.meta.url));

describe("a question with a graph under its text", () => {
  it("is cropped down to the graph's last ink, its axis numbers and lower half included", async () => {
    const [page] = await pdfPages(velocity);
    const all = questionsOn(page!);
    const question = all.find((found) => found.label === "1")!;
    const area = PDFQuestionReading.questionArea(question, all, [], page!);
    const scale = 2;
    const trimmed = withoutBlankBelow(area, await greyRegionOfPdf(velocity, 0, area, scale), scale);
    const lines = linesOf(page!, 0, page!.text.length);
    const minus2 = lines.find((line) => line.text.trim() === "-2")!.bounds;
    const footer = lines.find((line) => line.text.trim() === "1")!.bounds;
    // The «-2» under the axis, and the graph's lowest line just under it, are in.
    expect(Rects.minY(trimmed)).toBeLessThan(Rects.minY(minus2) - 2);
    // The blank under the graph and the page number are out.
    expect(Rects.minY(trimmed)).toBeGreaterThan(Rects.maxY(footer) + 150);
    expect(Rects.maxY(trimmed)).toBe(Rects.maxY(area));
  });

  it("keeps an area with no blank under its ink as it is", () => {
    const area = { x: 0, y: 0, width: 10, height: 20 };
    const grey = { width: 10, height: 20, pixels: new Uint8Array(200).fill(0) };
    expect(withoutBlankBelow(area, grey, 1)).toEqual(area);
  });
});
