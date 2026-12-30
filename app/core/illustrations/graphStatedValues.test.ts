// Test of 0.1.4: a definite integral's step «F(4) − F(0) = 4² − 0²» put «F(0) = 4² − 0² > 0» on the graph's axis.

import { describe, expect, it } from "vitest";
import { FunctionGraph } from "./functionGraph";

const marks = (lines: readonly string[]) =>
  FunctionGraph.spec(lines.map((text, step) => ({ text, step: step === 0 ? null : step })))?.marks ?? [];

describe("the values written on a graph", () => {
  it("are never a longer expression's", () => {
    for (const step of [
      "F(4) - F(0) = 4^2 - 0^2 = 16",
      "F(4) − F(0) = 16",
      String.raw`2 \cdot F(0) = 5`,
      "2F(0) = 5",
      "(F(4) + F(0)) = 16",
    ]) {
      const found = marks(["Seja F(x) = x^2.", step]);
      expect(found.filter((sample) => sample.x === 0 && !/^\s*F(0) = 0/.test(sample.label))).toEqual([]);
    }
  });

  it("are kept when the call stands alone, after a word or a bullet", () => {
    for (const step of ["F(3) = 9", "Como F(3) = 9, vem", "- F(3) = 9"]) {
      expect(marks(["Seja F(x) = x^2.", step]).some((sample) => sample.x === 3 && sample.y === 9)).toBe(true);
    }
  });

  it("are left out when the curve has another value there", () => {
    expect(marks(["Seja F(x) = x^2.", "F(3) = 7"]).filter((sample) => sample.x === 3)).toEqual([]);
  });
});
