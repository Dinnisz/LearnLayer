import { describe, expect, it } from "vitest";
import { Params } from "./figureCanvas";
import { surfaceFlux, surfaceFluxData, surfaceOf } from "./surfaceFlux";
import { PremadeFigures } from "../premadeFigure";

const params = (values: Record<string, string | number>) => new Params({ type: "surfaceFlux", params: values });
const value = (values: Record<string, string | number>) => surfaceFluxData(params(values))?.value ?? null;
const texts = (scene: { elements: { kind: string; text?: string | null }[] } | null) =>
  (scene?.elements ?? []).filter((e) => e.kind === "label").map((e) => e.text ?? "");
const PI = Math.PI;

describe("surface with a field", () => {
  it("Stokes on a paraboloid, a hemisphere, a cone and a triangle: the boundary's circulation", () => {
    const rotation = { field: "rotation", mode: "stokes" };
    expect(value({ ...rotation, surface: "paraboloid", c: 4, k: -1, bound: 0 })).toBeCloseTo(8 * PI, 2);
    expect(value({ ...rotation, surface: "hemisphere", r: 1 })).toBeCloseTo(2 * PI, 2);
    expect(value({ ...rotation, surface: "cone", k: 1, h: 2 })).toBeCloseTo(8 * PI, 2);
    // F = (z, x, y): rot F = (1, 1, 1) through the triangle x + y + z = 1, whose area vector is (1, 1, 1)/2.
    expect(value({ P: "z", Q: "x", R: "y", mode: "stokes", surface: "triangle" })).toBeCloseTo(1.5, 2);
  });

  it("Gauss on a sphere, a box, a closed cylinder, a closed paraboloid, a closed cone and a tetrahedron", () => {
    const radial = { field: "expansion", mode: "gauss" };
    expect(value({ ...radial, surface: "sphere", r: 1 })).toBeCloseTo(4 * PI, 1);
    expect(value({ P: "x^2", Q: "y^2", R: "z^2", mode: "gauss", surface: "box" })).toBeCloseTo(3, 2);
    expect(value({ ...radial, surface: "cylinder", r: 1, h: 2, closed: 1 })).toBeCloseTo(6 * PI, 1);
    expect(value({ ...radial, surface: "paraboloid", c: 4, k: -1, bound: 0, closed: 1 })).toBeCloseTo(24 * PI, 0);
    expect(value({ ...radial, surface: "cone", k: 1, h: 2, closed: 1 })).toBeCloseTo(8 * PI, 1);
    expect(value({ ...radial, surface: "triangle", closed: 1 })).toBeCloseTo(0.5, 2);
  });

  it("the flux through an open surface, outward through the side of a cylinder", () => {
    expect(value({ P: "x", Q: "y", R: "0", mode: "flux", surface: "cylinder", r: 1, h: 2 })).toBeCloseTo(4 * PI, 2);
    expect(value({ P: "0", Q: "0", R: "1", mode: "flux", surface: "hemisphere", r: 2 })).toBeCloseTo(4 * PI, 2);
  });

  it("a figure whose two integrals disagree is not shown", () => {
    // Rot F is zero off the z axis, but the circulation round it is 2π: Stokes does not hold, no figure.
    const vortex = { P: "-y/(x^2+y^2)", Q: "x/(x^2+y^2)", R: "0" };
    expect(surfaceFluxData(params({ ...vortex, mode: "stokes", surface: "hemisphere", r: 1 }))).toBeNull();
    // The flux of x/r³ out of the sphere is 4π, its divergence zero away from the origin.
    const inverse = { P: "x/(x^2+y^2+z^2)^1.5", Q: "y/(x^2+y^2+z^2)^1.5", R: "z/(x^2+y^2+z^2)^1.5" };
    expect(surfaceFluxData(params({ ...inverse, mode: "gauss", surface: "sphere", r: 1 }))).toBeNull();
  });

  it("refuses Stokes without a boundary, Gauss on an open surface and impossible sizes", () => {
    expect(surfaceFluxData(params({ field: "rotation", mode: "stokes", surface: "box" }))).toBeNull();
    expect(surfaceFluxData(params({ field: "rotation", mode: "gauss", surface: "hemisphere" }))).toBeNull();
    expect(surfaceOf(params({ surface: "paraboloid", c: 0, k: -1, bound: 1 }))).toBeNull();
    expect(surfaceOf(params({ surface: "box", x0: 1, x1: 0 }))).toBeNull();
    expect(surfaceOf(params({ surface: "torus" }))).toBeNull();
  });

  it("shows the surface, its normal, its boundary and the result, in Portuguese", () => {
    const scene = surfaceFlux(
      params({ field: "rotation", mode: "stokes", surface: "paraboloid", c: 4, k: -1, bound: 0 }),
      "",
      "Portuguese (Portugal)",
    );
    const words = texts(scene);
    expect(words).toContain("n");
    expect(words).toContain("∂S");
    expect(words.some((t) => t.startsWith("∮ F·dr = ∬ rot F·n dS = 25,1"))).toBe(true);
    expect(words.some((t) => t.includes("S: z = 4 − (x² + y²), z ≥ 0"))).toBe(true);
  });

  it("the mascot turns the view; the figure recompiles", () => {
    const figure = { type: "surfaceFlux", params: { field: "expansion", surface: "sphere" } };
    const premade = new PremadeFigures(figure);
    expect(premade.needsParameterRecompile).toBe(true);
    expect(new PremadeFigures(premade.mergingParameters({ view: 60 })).compile("", "English")).not.toBeNull();
  });
});
