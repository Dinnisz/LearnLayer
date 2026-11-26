import { expect, it } from "vitest";
import { Params, PlottedField } from "./figureCanvas";
import { greenIntegrals, theorem3DData, vectorTheoremFigures } from "./vectorTheorems";
it("checks Green independently and reverses orientation", () => {
  for (const sign of [-1, 1]) {
    const d = greenIntegrals(PlottedField.make("-y")!, PlottedField.make("x")!, 2, sign)!;
    expect(d.boundary).toBeCloseTo(sign * 8 * Math.PI, 5);
    expect(d.area).toBeCloseTo(d.boundary, 5);
  }
  expect(greenIntegrals(PlottedField.make("1/(x-x)")!, PlottedField.make("x")!, 1)).toBeNull();
});
it("distinguishes curl and divergence and handles zero and negative fields", () => {
  const d = theorem3DData(new Params({ type: "gaussTheorem", params: { rotation: -2, expansion: 3, radius: 2 } }))!;
  expect(d.divergence).toBe(9);
  expect(d.curl).toBe(-4);
  expect(d.flux).toBeCloseTo(96 * Math.PI);
  expect(d.circulation).toBeCloseTo(-16 * Math.PI);
  for (const type of ["stokesTheorem", "gaussTheorem"])
    expect(
      vectorTheoremFigures[type]!(new Params({ type, params: { rotation: 0, expansion: 0 } }), "", "English"),
    ).not.toBeNull();
});
