import { describe, expect, it } from "vitest";
import { bracketedBlock, textInSpot, type InkMap } from "./focusTint";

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

describe("a spot that cuts through a matrix (x' = Ax, x' = Bx, live test 2026-11-25)", () => {
  // «A = ( 3 −1 0 / 1 1 0 / 0 0 1 ) e B = ( 0 2 0 / 0 2 0 / 0 0 −1 )»: lines of text 14 px high, brackets 50 px.
  const ink = (rects: { x: number; y: number; width: number; height: number }[]): InkMap => ({
    width: 600,
    height: 120,
    at: (x, y) => rects.some((r) => x >= r.x && x < r.x + r.width && y >= r.y && y < r.y + r.height),
  });
  const matrix = (left: number) => [
    // The opening bracket (its ends curve in, above and below its straight run), its three rows of three entries,
    // the closing bracket.
    { x: left + 2, y: 12, width: 2, height: 9 },
    { x: left, y: 20, width: 2, height: 50 },
    { x: left + 2, y: 69, width: 2, height: 9 },
    ...[0, 1, 2].flatMap((row) =>
      [0, 1, 2].map((column) => ({ x: left + 10 + 22 * column, y: 22 + 16 * row, width: 8, height: 12 })),
    ),
    { x: left + 72, y: 12, width: 2, height: 9 },
    { x: left + 74, y: 20, width: 2, height: 50 },
    { x: left + 72, y: 69, width: 2, height: 9 },
  ];
  const page = ink([
    { x: 10, y: 38, width: 30, height: 14 }, // «A =»
    ...matrix(50),
    { x: 140, y: 38, width: 40, height: 14 }, // «e B =»
    ...matrix(190),
  ]);

  it("grows to the brackets of the matrix it is on", () => {
    // The model's spot on B: its first two columns only.
    expect(bracketedBlock({ x: 195, y: 25, width: 50, height: 40 }, page, 14)).toEqual({
      x: 189,
      y: 11,
      width: 78,
      height: 68,
    });
    // On A, a little wide.
    expect(bracketedBlock({ x: 40, y: 22, width: 95, height: 46 }, page, 14)?.x).toBe(49);
  });

  it("leaves a spot on words alone", () => {
    const words = ink([
      { x: 10, y: 10, width: 300, height: 14 },
      { x: 10, y: 28, width: 260, height: 14 },
    ]);
    expect(bracketedBlock({ x: 120, y: 8, width: 80, height: 18 }, words, 14)).toBeNull();
  });
});
