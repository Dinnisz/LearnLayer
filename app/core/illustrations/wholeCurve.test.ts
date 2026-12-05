// Dinis, 2026-11-24: «não cortar nada nos gráficos». C(j) of MatA 2026 12, with a mark at C = 15 000, was fitted round
// the mark and ran flat along the top. A curve with no spike is shown whole.

import { describe, expect, it } from "vitest";
import { Graphs } from "./graph";

const c = (j: number) => 500 * (1 + 100 / j) * ((1 + j / 100) ** 25 - 1);

describe("a curve with no spike", () => {
  it("is shown whole, its marks inside", () => {
    const samples = Array.from({ length: 60 }, (_, index) => c(0.2 + (2.8 * index) / 59));
    expect(Graphs.fittedWindow(samples, [15000, 0])).toBeNull();
  });

  it("is still cut over a spike many times taller", () => {
    const samples = Array.from({ length: 60 }, (_, index) => (index === 30 ? 1e6 : index / 10));
    expect(Graphs.fittedWindow(samples, [1, 2])).not.toBeNull();
  });
});
