// Questions 1 to 4 of a SAT practice test's module 2 (two columns) as a picture in Preview, their numbers, white on
// black, not read by the OCR. Preview gives the whole left column as one block: the lists of options tell the questions
// apart (live test 2026-12-31).

import { describe, expect, it } from "vitest";
import type { Rect } from "../pdf/page";
import { QuestionLocator, type GreyImage, type LocatorLine } from "./questionRegion";
import { ScreenQuestions } from "./screenQuestion";

const width = 1122;
const height = 882;

const lines: LocatorLine[] = (
  [
    ["12", 192, 85, 70, 62],
    ["Module", 506, 95, 57, 20],
    ["2", 527, 116, 15, 21],
    ["The line graph shows the estimated number of", 219, 228, 258, 15],
    ["chipmunks in a state park on April 1 of each year", 222, 243, 263, 18],
    ["from 1989 to 1999", 222, 256, 98, 17],
    ["Estimated number", 240, 287, 11, 96],
    ["200-", 271, 284, 26, 15],
    ["of chipmun", 253, 310, 16, 65],
    ["150-", 266, 306, 31, 15],
    ["Which expression is equivalent to 12x3 - 5x3?", 576, 230, 258, 20],
    ["A) 7x6", 577, 259, 44, 18],
    ["B) 17x3", 577, 285, 51, 18],
    ["C) 7x3", 577, 311, 44, 18],
    ["D) 17x6", 577, 336, 51, 20],
    ["Year", 375, 411, 31, 15],
    ["Based on the line graph, in which year was the", 217, 434, 258, 16],
    ["estimated number of chipmunks in the state park the", 219, 448, 290, 17],
    ["greatest?", 218, 465, 54, 20],
    ["A) 1989", 218, 492, 54, 15],
    ["B) 1994", 219, 514, 54, 15],
    ["C) 1995", 218, 535, 54, 15],
    ["D) 1998", 220, 556, 52, 16],
    ["x + y = 18", 682, 499, 60, 13],
    ["5y = x", 691, 518, 39, 14],
    ["What is the solution (x, y) to the given system of", 576, 548, 267, 18],
    ["equations?", 576, 566, 62, 18],
    ["A) (15, 3)", 577, 593, 59, 17],
    ["B) (16, 2)", 576, 618, 60, 15],
    ["C) (17,1)", 577, 641, 59, 15],
    ["D) (18, 0)", 577, 663, 59, 15],
    ["A fish swam a distance of 5,104 yards. How far did", 220, 709, 274, 18],
    ["the fish swim, in miles? (1 mile = 1,760 yards)", 219, 729, 253, 16],
    ["A) 0.3", 220, 753, 41, 15],
    ["B) 2.9", 220, 774, 41, 16],
    ["C) 3,344", 220, 793, 54, 16],
    ["D) 6,864", 220, 815, 55, 15],
  ] as [string, number, number, number, number][]
).map(([text, x, y, w, h]) => ({ text, rect: { x, y, width: w, height: h } }));

/** The page on the viewer's dark canvas, each line as a grey bar. */
function window(): GreyImage {
  const pixels = new Uint8Array(width * height).fill(51);
  const fill = (x: number, y: number, w: number, h: number, grey: number) => {
    for (let row = Math.max(0, y); row < Math.min(height, y + h); row += 1)
      pixels.fill(grey, row * width + Math.max(0, x), row * width + Math.min(width, x + w));
  };
  fill(152, 52, 786, height - 52, 255);
  for (const { rect } of lines) fill(rect.x, rect.y + 3, rect.width, rect.height - 6, 20);
  return { width, height, pixels };
}

const left = lines.filter((line) => line.rect.x < 500 && line.rect.y > 200);
const known: Rect = { x: 160, y: 205, width: 370, height: 640 };
const click = (text: string) => {
  const line = lines.find((other) => other.text.startsWith(text))!.rect;
  return QuestionLocator.locate({
    image: window(),
    window: { x: 0, y: 0, width, height },
    point: { x: line.x + 40, y: line.y + line.height / 2 },
    lines,
    known,
    wantsFigure: true,
  })!;
};

describe("a page of two columns whose question numbers were not read", () => {
  it("ends a question at its options, inside the page", () => {
    const region = click("The line graph");
    expect(region.text).toContain("D) 1998");
    expect(region.text).not.toContain("fish");
    expect(region.frame.x).toBeGreaterThanOrEqual(152);
    expect(region.frame.y + region.frame.height).toBeLessThan(660);
  });

  it("starts the next one under them, without the graph above", () => {
    const region = click("A fish swam");
    expect(region.text).toMatch(/^A fish swam/u);
    expect(region.frame.y).toBeGreaterThan(600);
  });

  it("sends the clicked question's text, not the whole block", () => {
    const block = ScreenQuestions.make({
      text: left.map((line) => line.text).join("\n"),
      frame: known,
      appName: "Preview",
      hasImage: false,
      method: "block",
    });
    const sent = ScreenQuestions.trimmed(block, click("The line graph")).text;
    expect(sent).toContain("greatest?");
    expect(sent).not.toContain("fish");
  });
});
