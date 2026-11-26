import { GenericSolidBuilder } from "./solidBuilder";
import { solidPartOpacity } from "./figureSteps";
import { expect, it } from "vitest";
import { moleculeOf, moleculePositions, molecularAngle, buildMolecule, moleculeAnswerAgrees } from "./molecule";
it("builds genuine 3D geometries and checks all equivalent bond angles", () => {
  for (const formula of ["H2O", "NH3", "CH4", "CCl4", "BF3", "CO2"]) {
    const spec = moleculeOf({ premade: { type: "molecule3d", params: { formula } } })!;
    expect(spec).not.toBeNull();
    const points = moleculePositions(spec);
    for (let i = 1; i < points.length; i++)
      for (let j = i + 1; j < points.length; j++)
        expect(molecularAngle(points[i]!, points[j]!)).toBeCloseTo(spec.angle, 5);
    const built = buildMolecule(spec);
    expect(built.pieces.length).toBeGreaterThan(4);
    for (const piece of built.pieces)
      expect(solidPartOpacity(piece.name, GenericSolidBuilder.order(built), null)).toBe(1);
  }
});
it("rejects invented chemistry, wrong angles and mismatched answers", () => {
  expect(moleculeOf({ premade: { type: "molecule3d", params: { formula: "XYZ" } } })).toBeNull();
  const figure = { type: "molecule3d", params: { formula: "H2O", angle: 180 } };
  expect(moleculeOf({ premade: figure })).toBeNull();
  expect(moleculeAnswerAgrees({ type: "molecule3d", params: { formula: "H2O" } }, "Ângulo = 180°")).toBe(false);
});
