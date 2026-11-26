import { expect, it } from "vitest";
import { GenericSolids, SafeFormula } from "./solid";
import { surfaceDifferential } from "./surfaceAnalysis";
import { GenericSolidBuilder } from "./solidBuilder";
it("computes tangent plane and classifies regular and critical points", () => {
  const f = SafeFormula.make("x^2+2*y^2", ["x", "y"])!;
  const d = surfaceDifferential(f, 1, 2)!;
  expect(d.fx).toBeCloseTo(2);
  expect(d.fy).toBeCloseTo(8);
  expect(d.tangent(2, 3)).toBeCloseTo(19);
  for (const [text, kind] of [
    ["x^2+y^2", "minimum"],
    ["-x^2-y^2", "maximum"],
    ["x^2-y^2", "saddle"],
    ["x^4+y^4", "inconclusive"],
  ])
    expect(surfaceDifferential(SafeFormula.make(text!, ["x", "y"])!, 0, 0)?.classification).toBe(kind);
});
it("builds tangent plane and both actual surface sections with the existing builder", () => {
  const solid = GenericSolids.fromParams({ kind: "surface", z: "x^2-y^2", x: [-2, 2], y: [-2, 2], analysis: true })!;
  const built = GenericSolidBuilder.build(solid)!;
  expect(built.pieces.map((p) => p.name)).toEqual(
    expect.arrayContaining(["surface", "tangentPlane", "partialX", "partialY", "point"]),
  );
  expect(
    GenericSolids.fromParams({ kind: "surface", z: "x^2", x: [-2, 2], y: [-2, 2], analysis: true, atX: 3 }),
  ).toBeNull();
});
