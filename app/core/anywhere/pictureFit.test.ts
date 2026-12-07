import { describe, expect, it } from "vitest";
import { fittedPicture } from "./pictureFit";

const picture = (width: number, height: number) => ({
  width,
  height,
  bgra: Uint8Array.from({ length: width * height * 4 }, (_, index) => Math.floor(index / (width * 4)) % 256),
});

describe("a window's picture cut to its frame", () => {
  it("drops the strip over the frame (a full-screen toolbar) and moves the lines up with it", () => {
    // Preview in full screen, 2026-12-07: a 1470 × 919 pt frame, a 2940 × 1998 px picture (80 pt of toolbar on top).
    const lines = [
      { text: "05-chemistry-molecular-geometry.pdf", rect: { x: 300, y: 26, width: 518, height: 30 } },
      { text: "1. [12 points]", rect: { x: 576, y: 218, width: 230, height: 52 } },
    ];
    const fitted = fittedPicture(picture(2940, 1998), lines, 1470, 919);
    expect(fitted.picture.height).toBe(1838);
    expect(fitted.picture.bgra.length).toBe(2940 * 1838 * 4);
    // The first row kept is the picture's row 160.
    expect(fitted.picture.bgra[0]).toBe(160);
    expect(fitted.lines.map((line) => line.text)).toEqual(["1. [12 points]"]);
    expect(fitted.lines[0]!.rect.y).toBe(58);
  });

  it("leaves a picture that fits its frame as it was", () => {
    const lines = [{ text: "x", rect: { x: 0, y: 10, width: 5, height: 5 } }];
    const shot = picture(200, 101);
    const fitted = fittedPicture(shot, lines, 100, 50);
    expect(fitted.picture).toBe(shot);
    expect(fitted.lines).toEqual(lines);
  });
});
