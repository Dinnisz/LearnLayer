import { describe, expect, it } from "vitest";
import { clean, safeRect } from "./safeArea";

describe("the stage's edges clear of the Dock (prompt of 2026-11-24, point 3)", () => {
  it("leave the part of the stage the Dock doesn't cover", () => {
    // Dock below, 70 pt tall, on a 1440 × 900 stage.
    expect(safeRect(1440, 900, { top: 0, right: 0, bottom: 70, left: 0 })).toEqual({
      x: 0,
      y: 0,
      width: 1440,
      height: 830,
    });
    // Dock on the right.
    expect(safeRect(1440, 900, { top: 0, right: 64, bottom: 0, left: 0 })).toEqual({
      x: 0,
      y: 0,
      width: 1376,
      height: 900,
    });
  });

  it("are none on Windows, and never anything absurd", () => {
    expect(safeRect(1920, 1040)).toEqual({ x: 0, y: 0, width: 1920, height: 1040 });
    expect(clean({ top: -3, right: Number.NaN, bottom: 5000, left: 64.4 })).toEqual({
      top: 0,
      right: 0,
      bottom: 0,
      left: 64,
    });
  });
});
