import { describe, expect, it } from "vitest";
import type { SignTable } from "./signTable";
import { VariationAgreement } from "./variationAgreement";

const table = {
  variable: "x",
  points: [
    { text: "-∞", value: null },
    { text: "0", value: 0 },
    { text: "3", value: 3 },
  ],
  rows: [
    { name: "x", expression: "x", cells: ["-", "0", "+"] },
    { name: "f'(x)", expression: "x*(exp(3-x)-1)", cells: ["-", "0", "+"] },
  ],
  variation: { name: "f", expression: null, cells: ["↘", "4-e^3", "↗"] },
} as unknown as SignTable;

describe("a written answer against its own variation table (live test 2026-11-23)", () => {
  it("is caught when it says the opposite", () => {
    expect(
      VariationAgreement.contradicts(
        "f é estritamente crescente em ]-∞, 2] e estritamente decrescente em [2, 3[; tem um máximo relativo em x = 2.",
        table,
      ),
    ).toBe(true);
    expect(VariationAgreement.contradicts("f is decreasing on ]-∞, 0] and has a maximum at x = 0.", table)).toBe(true);
  });

  it("passes when it agrees, or says too little to tell", () => {
    expect(
      VariationAgreement.contradicts(
        "A função f é estritamente decrescente em ]-∞, 0] e estritamente crescente em [0, 3[. Apresenta um mínimo relativo em x = 0.",
        table,
      ),
    ).toBe(false);
    expect(VariationAgreement.contradicts("f(0) = 4 − e³", table)).toBe(false);
  });

  it("reads the derivative's signs when there is no variation row", () => {
    const signsOnly = { ...table, variation: null } as unknown as SignTable;
    expect(VariationAgreement.contradicts("f é crescente e depois decrescente.", signsOnly)).toBe(true);
  });
});
