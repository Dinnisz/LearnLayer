// Mac report D, point 12: the crop of an English question took the line printed under it for the answer. A thin
// stroke below a question's last line (VectorBoxes.isFlatRule in the Swift app) is not part of the question.

import { describe, expect, it } from "vitest";
import { QuestionLocator, type GreyImage, type LocatorLine } from "./questionRegion";

const width = 1000;
const height = 700;

const lines: LocatorLine[] = (
  [
    ["2.", 100, 100, 14, 15],
    ["Explain, in your own words, why the author chose to end the story in this way.", 124, 100, 560, 15],
    ["Give two reasons from the text.", 124, 120, 230, 15],
    ["3.", 100, 420, 14, 15],
    ["Describe the narrator.", 124, 420, 170, 15],
  ] as const
).map(([text, x, y, w, h]) => ({ text, rect: { x, y, width: w, height: h } }));

function page(): GreyImage {
  const pixels = new Uint8Array(width * height).fill(255);
  const fill = (x: number, y: number, w: number, h: number, grey: number) => {
    for (let row = y; row < y + h; row += 1)
      for (let column = x; column < x + w; column += 1) pixels[row * width + column] = grey;
  };
  for (const line of lines) fill(line.rect.x, line.rect.y + 3, line.rect.width, line.rect.height - 6, 20);
  // The answer space: a rule across the column, well under the question.
  fill(124, 260, 600, 2, 20);
  return { width, height, pixels };
}

describe("the line printed for the answer under a question", () => {
  it("is left out of the question's crop", () => {
    const region = QuestionLocator.locate({
      image: page(),
      window: { x: 0, y: 0, width, height },
      point: { x: 300, y: 108 },
      lines,
    })!;
    expect(region.label).toBe("2.");
    expect(region.frame.y + region.frame.height).toBeLessThan(200);
    expect(region.hasFigure).toBe(false);
  });
});
