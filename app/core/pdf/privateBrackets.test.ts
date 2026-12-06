import { describe, expect, it } from "vitest";
import { pageTextFromRuns, withPrivateOpeningBrackets, type TextRun } from "./pdfjsText";
import { questionsOn } from "../problems/questionDetector";

const run = (str: string, x: number, baseline: number, width: number, size = 11): TextRun => ({
  str,
  transform: [size, 0, 0, size, x, baseline],
  width,
  height: size,
});

describe("private-use opening brackets", () => {
  it("reads a private glyph before text that closes a bracket as its opener", () => {
    expect(withPrivateOpeningBrackets("1. \uE08312 points]")).toBe("1. [12 points]");
    expect(withPrivateOpeningBrackets("\uE083a, b)")).toBe("(a, b)");
  });

  it("leaves a private glyph that opens nothing as it is", () => {
    expect(withPrivateOpeningBrackets("x \uF0B7 y")).toBe("x \uF0B7 y");
    expect(withPrivateOpeningBrackets("\uE083 [1] and\n2]")).toBe("\uE083 [1] and\n2]");
  });

  // Chrome's PDF of an exam set in Inter: «1. [12 points]» with the «[» as U+E083 (Hero practice exam, 2026-12-06).
  it("finds the questions whose points open with Chrome's private «[»", () => {
    const question = (number: number, top: number) => [
      run(`${number}.`, 45, top, 9.9, 13),
      run(" ", 54.9, top, 6, 13),
      run("\uE083", 59.4, top, 3.5, 9.5),
      run("10 points]", 63, top, 44.3, 9.5),
      { ...run("Find the area of the region.", 45, top - 22, 150), hasEOL: true },
      run("(a) Set up the integral.", 45, top - 44, 130),
      { ...run("", 45, top - 44, 0), hasEOL: true },
      run("(b) Evaluate it.", 45, top - 66, 90),
    ];
    const pages: ReturnType<typeof pageTextFromRuns>[] = [];
    const page = pageTextFromRuns([...question(1, 700), ...question(2, 560)], {
      index: 0,
      mediaBox: { x: 0, y: 0, width: 595, height: 842 },
      page: (index) => pages[index] ?? null,
      pageCount: () => 1,
    });
    pages.push(page);
    expect(page.text).toContain("1. [10 points]");
    expect(page.boxes.length).toBe(page.text.length);
    const found = questionsOn(page);
    expect(found.map((q) => q.label)).toEqual(["1", "1(a)", "1(b)", "2", "2(a)", "2(b)"]);
    expect(found.find((q) => q.label === "1(b)")!.text).not.toContain("2.");
  });
});
