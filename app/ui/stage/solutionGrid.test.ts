import { describe, expect, it } from "vitest";
import { sidePlacement, solutionGrid } from "./solutionGrid";

// The body is the window less two 28-point margins.
const body = (window: number) => window - 56;

describe("the solution's formulas without a figure (FQA 1.2, Codex round 3, P10)", () => {
  it("follow the work in one column at 980 pt, never pinned over the question", () => {
    const grid = solutionGrid(body(980), false, true, false);
    expect(grid).toBeUndefined();
    expect(sidePlacement(grid)).toBe("afterWork");
  });

  it("keep a pinned right column from 1000 pt", () => {
    const grid = solutionGrid(body(1212), false, true, false);
    expect(grid?.gridTemplateColumns).toBeDefined();
    expect(sidePlacement(grid)).toBe("pinned");
  });

  it("have no column before the body is measured", () => {
    expect(sidePlacement(solutionGrid(0, true, true, false))).toBe("afterWork");
  });
});
