import { expect, it } from "vitest";
import { Params, PlottedField } from "./figureCanvas";
import { greenIntegrals, greenResult, theorem3DData, vectorTheoremFigures } from "./vectorTheorems";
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
it("checks Green on a rectangle and a triangle, whatever order the corners come in", () => {
  const green = (values: Record<string, string | number | number[]>) =>
    new Params({ type: "greenTheorem", params: { P: "-y", Q: "x", ...values } });
  // ∮ −y dx + x dy is twice the area.
  const rectangle = greenResult(green({ region: "rectangle", x0: 0, x1: 2, y0: 0, y1: 1 }))!;
  expect(rectangle.boundary).toBeCloseTo(4, 4);
  expect(rectangle.area).toBeCloseTo(4, 4);
  const clockwise = greenResult(green({ region: "triangle", vertices: [0, 0, 0, 1, 1, 0] }))!;
  expect(clockwise.boundary).toBeCloseTo(1, 4);
  expect(clockwise.area).toBeCloseTo(1, 4);
  const reversed = greenResult(green({ region: "triangle", vertices: [0, 0, 1, 0, 0, 1], orientation: -1 }))!;
  expect(reversed.boundary).toBeCloseTo(-1, 4);
  // P = x y², Q = x² y: ∬ (2xy − 2xy) dA = 0 on any region.
  const zero = greenResult(green({ P: "x*y^2", Q: "x^2*y", region: "triangle", vertices: [0, 0, 2, 0, 0, 3] }))!;
  expect(zero.boundary).toBeCloseTo(0, 4);
  expect(greenResult(green({ region: "triangle", vertices: [0, 0, 1, 1, 2, 2] }))).toBeNull();
  expect(greenResult(green({ region: "rectangle", x0: 1, x1: 0 }))).toBeNull();
  const scene = vectorTheoremFigures.greenTheorem!(
    green({ region: "rectangle", x0: 0, x1: 2, y0: 0, y1: 1 }),
    "",
    "English",
  )!;
  expect(scene.elements.some((e) => e.kind === "label" && e.text?.startsWith("∮ P dx + Q dy ≈ 4"))).toBe(true);
  expect(scene.parameters?.map((p) => p.name)).toEqual(["orientation"]);
});
