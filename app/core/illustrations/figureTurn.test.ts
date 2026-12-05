import { describe, expect, it } from "vitest";
import { draggedView, figureValues, turnable } from "./figureTurn";
import { PremadeFigures, type PremadeFigure } from "./premadeFigure";

const compile = (figure: PremadeFigure) => new PremadeFigures(figure).compile("", "English");
const lines = (figure: PremadeFigure) =>
  JSON.stringify((compile(figure)?.elements ?? []).filter((e) => e.kind === "line" || e.kind === "arrow"));

/** The figures of space drawn in the projected canvas: each must be turnable by the student. */
const space: PremadeFigure[] = [
  { type: "stokesTheorem", params: { rotation: 1, expansion: 1, radius: 1, tilt: 0.5 } },
  { type: "gaussTheorem", params: { rotation: 1, expansion: 1, radius: 1 } },
  { type: "vectorField3D", params: { field: "rotation", x: 1, y: 0, z: 0.5 } },
  { type: "surfaceFlux", params: { field: "rotation", mode: "stokes", surface: "hemisphere", r: 1 } },
  { type: "cylindricalSpherical", params: { system: "spherical", r: 3, theta: 50, phi: 40 } },
];

describe("the student turns a figure of space, and nothing else", () => {
  it.each(space.map((figure) => [figure.type, figure] as const))("%s has a turn and recompiles turned", (_, figure) => {
    const built = compile(figure)!;
    expect(turnable(built.parameters, null)).toBe(true);
    const premade = new PremadeFigures(figure);
    expect(premade.needsParameterRecompile).toBe(true);
    const turned = premade.mergingParameters({ view: 60 });
    expect(compile(turned)).not.toBeNull();
    expect(lines(turned)).not.toEqual(lines(figure));
    // The rest of the figure is the exercise's: only the turn changed.
    expect({ ...turned.params, view: undefined }).toEqual({ ...figure.params, view: undefined });
  });

  it("a flat figure has no turn, and a beat holding a turn takes it from the student", () => {
    const green = compile({ type: "greenTheorem", params: { P: "-y", Q: "x", radius: 1 } })!;
    expect(turnable(green.parameters, null)).toBe(false);
    const gauss = compile(space[1]!)!;
    expect(turnable(gauss.parameters, { view: 30 })).toBe(false);
    expect(turnable(gauss.parameters, { radius: 2 })).toBe(true);
  });

  it("dragging turns half a degree per pixel, within −180° … 180°, and the beat's values win", () => {
    expect(draggedView(-30, 20)).toBe(-40);
    expect(draggedView(-30, -100)).toBe(20);
    expect(draggedView(170, -100)).toBe(180);
    expect(draggedView(-170, 100)).toBe(-180);
    expect(figureValues(null, null)).toBeNull();
    expect(figureValues(45, null)).toEqual({ view: 45 });
    expect(figureValues(45, { view: 90, radius: 2 })).toEqual({ view: 90, radius: 2 });
    expect(figureValues(null, { radius: 2 })).toEqual({ radius: 2 });
  });
});
