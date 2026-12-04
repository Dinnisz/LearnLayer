// Review of 2026-11-23, A1: on a Mac a click read the line 40–60 pt above it. The debug file says, for each click
// read from a PDF, the page's line where the click was placed and the line read on the screen under it: the same line
// when the placement is right, two lines apart when it is off.

import { describe, expect, it } from "vitest";
import { pageFromLines, sansAdvance } from "../pdf/page";
import { PDFQuestionReading, type Placement } from "./pdfQuestionRead";

const texts = ["2.1. Estude a continuidade de f.", "2.2. Estude f quanto à monotonia.", "2.3. Mostre que existe c."];
const page = pageFromLines(
  texts.map((text, row) => ({ text, x: 60, baseline: 700 - 40 * row, fontSize: 11, advance: sansAdvance })),
);
// The screen shows the page at scale 1, its top at y 0: page y = 842 − screen y.
const right: Placement = { page, pageUnitsPerPoint: 1, tx: 0, ty: 842, residual: 0, anchors: 3 };
const screenLines = texts.map((text, row) => ({
  text,
  rect: { x: 60, y: 842 - (700 - 40 * row) - 9, width: 200, height: 12 },
}));

describe("the debug file's report of a click", () => {
  it("names the same line on both sides when the placement is right", () => {
    const report = PDFQuestionReading.clickReport(screenLines, { x: 100, y: 842 - 663 }, right);
    expect(report.pageLine).toBe(texts[1]);
    expect(report.screenLine).toBe(texts[1]);
  });

  it("names two different lines when the placement is 40 pt off", () => {
    const off: Placement = { ...right, ty: right.ty + 40 };
    const report = PDFQuestionReading.clickReport(screenLines, { x: 100, y: 842 - 663 }, off);
    expect(report.screenLine).toBe(texts[1]);
    expect(report.pageLine).toBe(texts[0]);
  });
});
