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

it("names, for a lesson, parts the figure really has: the central atom first, then the others and the angle", async () => {
  const { moleculeParts } = await import("./molecule");
  const { LessonFigureText } = await import("../lesson/lessonFigure");
  for (const formula of ["H2O", "NH3", "CH4", "CCl4", "BF3", "CO2"]) {
    const spec = moleculeOf({ premade: { type: "molecule3d", params: { formula } } })!;
    const parts = moleculeParts(spec);
    const drawn = GenericSolidBuilder.order(buildMolecule(spec));
    for (const part of parts) expect(drawn, `${formula} ${part.id}`).toContain(part.id);
    expect(parts[0]!.meaning).toContain("central atom");
    // Lighting an atom dims the rest of the molecule.
    expect(solidPartOpacity(parts[1]!.id, drawn, { highlight: parts[1]!.id, assembleStep: null })).toBe(1);
    expect(solidPartOpacity(parts[0]!.id, drawn, { highlight: parts[1]!.id, assembleStep: null })).toBe(0.3);
  }
  const water = moleculeOf({ premade: { type: "molecule3d", params: { formula: "H2O" } } })!;
  expect(LessonFigureText.molecule(water)).toBe(
    "the molecule H2O in 3D (balls and bonds), bent geometry, bond angle 104.5° (the app's reference value). " +
      "The student can turn it and explore the angle. Parts in order: atom0 (O, the central atom); atom1 (H); " +
      "atom2 (H); angle (the arc of the 104.5° bond angle).",
  );
});
