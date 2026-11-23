// Mac report 2026-11-23, C3: with the question's number scrolled out of the window, a question was cut in two at its
// centred formula. The block above ends «… é dado, em função da taxa de juro anual, j, em percentagem, por», so the
// question goes on past the formula; a click under the formula takes the block above too.

import { describe, expect, it } from "vitest";
import { QuestionLocator, type GreyImage, type LocatorLine } from "./questionRegion";

const width = 1000;
const height = 700;

const lines: LocatorLine[] = (
  [
    ["Admita que o capital acumulado ao fim de 25 anos, C, em euros,", 100, 60, 520, 15],
    ["é dado, em função da taxa de juro anual, j, em percentagem, por", 100, 80, 520, 15],
    ["C(j) = 500(1 + 100/j)((1 + j/100)^25 - 1)", 300, 150, 300, 15],
    ["A Inês pretende obter, no final dos 25 anos, um capital de 15 000 euros.", 100, 230, 560, 15],
    ["Determine, recorrendo à calculadora, a taxa de juro anual.", 100, 250, 460, 15],
  ] as const
).map(([text, x, y, w, h]) => ({ text, rect: { x, y, width: w, height: h } }));

function page(): GreyImage {
  const pixels = new Uint8Array(width * height).fill(255);
  const fill = (x: number, y: number, w: number, h: number, grey: number) => {
    for (let row = y; row < y + h; row += 1)
      for (let column = x; column < x + w; column += 1) pixels[row * width + column] = grey;
  };
  for (const line of lines) fill(line.rect.x, line.rect.y + 3, line.rect.width, line.rect.height - 6, 20);
  return { width, height, pixels };
}

const locate = (y: number) =>
  QuestionLocator.locate({ image: page(), window: { x: 0, y: 0, width, height }, point: { x: 300, y }, lines })!;

describe("a question with its formula set apart", () => {
  it("is read whole from a click above the formula", () => {
    const region = locate(88);
    expect(region.frame.y).toBeLessThan(70);
    expect(region.frame.y + region.frame.height).toBeGreaterThan(260);
  });

  it("is read whole from a click under the formula", () => {
    const region = locate(258);
    expect(region.frame.y).toBeLessThan(70);
    expect(region.frame.y + region.frame.height).toBeGreaterThan(260);
  });
});
