import { describe, expect, it } from "vitest";
import { textInSpot } from "./focusTint";

// Two lines of a statement and, under them, a figure with no text.
const lines = [
  { x: 10, y: 10, width: 300, height: 14 },
  { x: 10, y: 28, width: 260, height: 14 },
];

describe("a step's spot on the question", () => {
  it("is coloured when it is on the statement's words or formula", () => {
    // A word of the first line, the spot a little taller than the line.
    expect(textInSpot({ x: 120, y: 8, width: 80, height: 18 }, lines)).toEqual([
      { x: 120, y: 10, width: 80, height: 14 },
    ]);
    // Over both lines.
    expect(textInSpot({ x: 20, y: 10, width: 200, height: 32 }, lines)).toHaveLength(2);
  });

  it("colours a formula of many small pieces in a spot with room round it (MatA 2026, item 11)", () => {
    // The crop's pieces of «w = (−√3 + i³⁷)/(2e^{i(−5π/6)})» and the model's spot, as measured live.
    const formula = [
      { x: 386.96, y: 31.02, width: 9.76, height: 17.55 },
      { x: 400.48, y: 25.08, width: 56.34, height: 27.91 },
      { x: 433.4, y: 23.41, width: 40.18, height: 19.14 },
      { x: 439.62, y: 39.83, width: 28.71, height: 17.2 },
      { x: 419.99, y: 49.38, width: 7.31, height: 17.55 },
      { x: 428.52, y: 49.38, width: 6.49, height: 17.55 },
      { x: 454.84, y: 49.39, width: 5.49, height: 13.16 },
      { x: 457.51, y: 25.0, width: 4.07, height: 17.55 },
      { x: 480.47, y: 33.32, width: 3.39, height: 14.63 },
    ];
    const statement = [{ x: 31.5, y: 31.02, width: 347.58, height: 17.55 }, ...formula];
    const spot = { x: 388.07, y: 10.45, width: 130.6, height: 92.36 };
    expect(textInSpot(spot, statement)).not.toBeNull();
  });

  it("keeps its ring on a figure, or with no text read", () => {
    // A figure's spot with no text, or a lone label in its corner.
    expect(textInSpot({ x: 40, y: 80, width: 120, height: 90 }, lines)).toBeNull();
    expect(textInSpot({ x: 250, y: 20, width: 100, height: 100 }, lines)).toBeNull();
    // A figure's labels scattered over it: their box is mostly drawing.
    const labels = [
      { x: 100, y: 100, width: 8, height: 14 },
      { x: 200, y: 180, width: 8, height: 14 },
      { x: 150, y: 140, width: 8, height: 14 },
    ];
    expect(textInSpot({ x: 90, y: 90, width: 130, height: 110 }, labels)).toBeNull();
    expect(textInSpot({ x: 120, y: 8, width: 80, height: 18 }, null)).toBeNull();
    expect(textInSpot({ x: 120, y: 8, width: 0, height: 18 }, lines)).toBeNull();
  });
});
