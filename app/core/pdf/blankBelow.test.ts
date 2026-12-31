// Dinis, 2026-12-08, «Try It - Reading a Velocity Graph.pdf»: the stage showed the graph cut at its time axis (the axis
// numbers under it were taken for the page's footer). Its area now runs down past them, and the blank paper under the
// graph is left out, so the crop is the question and its whole graph.

import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";
import { questionsOn } from "../problems/questionDetector";
import { PDFQuestionReading } from "../anywhere/pdfQuestionRead";
import { greyRegionOfPdf } from "../testing/renderRegion";
import { pdfPages } from "../testing/testPages";
import { footReach, withoutBlankBelow, withSquareFoot } from "./blankBelow";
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

describe("a crop's foot (Dinis's exams, 2026-12-31)", () => {
  const width = 100;
  const area = { x: 0, y: 100, width, height: 40 };
  /** A page of blank paper `footReach` taller than the area, with ink where `ink` says. */
  const drawn = (ink: (row: number, column: number) => boolean) => {
    const height = area.height + footReach;
    const pixels = new Uint8Array(width * height).fill(255);
    for (let row = 0; row < height; row += 1)
      for (let column = 0; column < width; column += 1) if (ink(row, column)) pixels[row * width + column] = 0;
    return { width, height, pixels };
  };
  const text = (row: number) => row >= 5 && row < 20;

  it("leaves out the top edge of the next question's label (Geografia A 2026 1.3)", () => {
    const grey = drawn((row, column) => text(row) || (row >= 39 && row < 50 && column < 30));
    const squared = withSquareFoot(area, grey, 1);
    expect(squared.height).toBeLessThan(39);
    expect(squared.height).toBeGreaterThan(20);
    expect(squared.y + squared.height).toBe(140);
  });

  it("takes a table down to the line that closes it (BG 2026 I.7)", () => {
    const grey = drawn(
      (row, column) => (row < 45 && (column === 5 || column === 90)) || (row === 44 && column >= 5 && column <= 90),
    );
    expect(withSquareFoot(area, grey, 1).height).toBeGreaterThanOrEqual(45);
  });

  it("keeps a last line of text at the foot, and upright rules nothing closes", () => {
    const last = drawn((row) => text(row) || (row >= 30 && row < 40));
    expect(withSquareFoot(area, last, 1)).toEqual(area);
    const open = drawn((_, column) => column === 5 || column === 90);
    expect(withSquareFoot(area, open, 1)).toEqual(area);
  });
});
