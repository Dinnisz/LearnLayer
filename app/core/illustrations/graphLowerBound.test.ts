// Overnight test of 2026-12-12 (M02): «a particle … whose velocity at time t ≥ 0 is given by v(t) = …» drew v from
// t = −5 to 5, half the curve at times that do not exist. A bound on one side only now starts the graph.

import { describe, expect, it } from "vitest";
import { FunctionGraph, lowerBound } from "./functionGraph";

describe("a variable bounded on one side", () => {
  it("is read in the ways a statement writes it", () => {
    expect(lowerBound("velocity at time t ≥ 0 is given by", "t")).toBe(0);
    expect(lowerBound(String.raw`para $t \geq 2$`, "t")).toBe(2);
    expect(lowerBound("x > -1", "x")).toBe(-1);
    expect(lowerBound("x ≥ 1 e x ≥ 3", "x")).toBe(1);
    // Another variable, or a bound on both sides, is not this one's floor.
    expect(lowerBound("y ≥ 0", "x")).toBeNull();
    expect(lowerBound("0 ≤ t ≤ 12", "t")).toBeNull();
    expect(lowerBound("ax ≥ 2", "x")).toBeNull();
  });

  it("starts the graph there, and leaves a graph with no bound as it was", () => {
    const bounded = FunctionGraph.spec([
      { text: "A particle's velocity at time t ≥ 0 is v(t) = t^2 - 4t + 3.", step: null },
    ]);
    expect(bounded).not.toBeNull();
    expect(bounded!.xMin).toBeGreaterThanOrEqual(-0.25);
    expect(bounded!.xMax).toBeGreaterThan(4);
    const free = FunctionGraph.spec([{ text: "Seja f(x) = x^2 - 4x + 3.", step: null }]);
    expect(free).not.toBeNull();
    expect([free!.xMin, free!.xMax]).toEqual([-5, 5]);
  });
});
