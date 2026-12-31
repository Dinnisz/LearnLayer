import { describe, expect, it } from "vitest";
import { keepsColours, onPaper, pictureBoxes } from "./pagePhotos";

/** 100 × 100 pixels, each coloured by `at`. */
function picture(at: (x: number, y: number) => [number, number, number, number?]): Uint8ClampedArray {
  const data = new Uint8ClampedArray(100 * 100 * 4);
  for (let y = 0; y < 100; y += 1)
    for (let x = 0; x < 100; x += 1) {
      const [r, g, b, a = 255] = at(x, y);
      data.set([r, g, b, a], (y * 100 + x) * 4);
    }
  return data;
}

describe("pagePhotos", () => {
  it("keeps the colours of a photograph, a map and a spectrum on black", () => {
    expect(keepsColours(picture((x, y) => [(x * 7) % 230, (y * 5) % 230, ((x + y) * 3) % 230]))).toBe(true);
    expect(keepsColours(picture((x) => (x < 40 ? [130, 210, 240] : [160, 185, 90])))).toBe(true);
    expect(keepsColours(picture((x) => (x % 25 === 0 ? [240, 60, 40] : [0, 0, 0])))).toBe(true);
  });

  it("reads a formula or a chart on white, or on nothing, as ink", () => {
    expect(keepsColours(picture((x, y) => (x % 10 === 0 && y > 30 ? [20, 20, 20] : [255, 255, 255])))).toBe(false);
    expect(keepsColours(picture((x) => (x % 10 === 0 ? [20, 20, 20] : [0, 0, 0, 0])))).toBe(false);
    expect(keepsColours(picture((x, y) => (x % 4 === 0 && y > 20 ? [40, 90, 200] : [255, 255, 255])))).toBe(false);
  });

  it("puts a picture's corners in the canvas's pixels, cut at its edges, and leaves an icon out", () => {
    // Bottom-left, top-left and bottom-right… any three corners, as fractions.
    expect(pictureBoxes([0.5, 0.2, 0.5, 0.6, 1.2, 0.2], 200, 100)).toEqual([]);
    expect(pictureBoxes([0.5, 0.2, 0.5, 0.8, 1.2, 0.2], 200, 100)).toEqual([{ x: 100, y: 20, width: 100, height: 60 }]);
    expect(pictureBoxes([0.1, 0.1, 0.1, 0.15, 0.15, 0.1], 200, 100)).toEqual([]);
    expect(pictureBoxes(null, 200, 100)).toEqual([]);
  });

  it("sets a map's black legend, drawn on nothing, on white", () => {
    const data = new Uint8ClampedArray([0, 0, 0, 0, 0, 0, 0, 255, 100, 0, 200, 51]);
    onPaper(data);
    expect([...data]).toEqual([255, 255, 255, 255, 0, 0, 0, 255, 224, 204, 244, 255]);
  });
});
