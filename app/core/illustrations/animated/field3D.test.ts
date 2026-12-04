import { describe, expect, it } from "vitest";
import { Params } from "./figureCanvas";
import { divergenceCurl, field3D, field3DData, fieldLine, vectorField3D } from "./field3D";
import { PremadeFigures } from "../premadeFigure";

const params = (values: Record<string, string | number>) => new Params({ type: "vectorField3D", params: values });
const texts = (scene: { elements: { kind: string; text?: string | null }[] } | null) =>
  (scene?.elements ?? []).filter((e) => e.kind === "label").map((e) => e.text ?? "");

describe("vector field in space", () => {
  it("computes div and rot of the named fields", () => {
    const at = (field: string, x: number, y: number, z: number) =>
      divergenceCurl(field3D(params({ field }))!, x, y, z)!;
    const rotation = at("rotation", 1, 2, 3);
    expect(rotation.divergence).toBeCloseTo(0, 6);
    expect(rotation.curl.map((c) => Math.round(c * 1e6) / 1e6)).toEqual([0, 0, 2]);
    expect(at("expansion", 1, -1, 2).divergence).toBeCloseTo(3, 6);
    expect(at("saddle", 0.5, 0.5, 0).divergence).toBeCloseTo(0, 6);
    const product = at("product", 1, 2, 3);
    expect(product.divergence).toBeCloseTo(0, 6);
    for (const c of product.curl) expect(c).toBeCloseTo(0, 6);
  });

  it("reads P, Q, R in x, y, z and refuses anything else", () => {
    const f = field3D(params({ P: "x*z", Q: "y^2", R: "-z" }))!;
    const d = divergenceCurl(f, 1, 2, 3)!;
    expect(d.divergence).toBeCloseTo(3 + 4 - 1, 5);
    expect(d.curl[1]).toBeCloseTo(1, 5);
    expect(field3D(params({ P: "x*t", Q: "y", R: "z" }))).toBeNull();
    expect(field3D(params({ field: "vortex" }))).toBeNull();
  });

  it("a field line of the rotation stays on its circle and inside the cube", () => {
    const f = field3D(params({ field: "rotation" }))!;
    const path = fieldLine(f, [1, 0, 0.5], 2, 0.08);
    expect(path.length).toBeGreaterThan(40);
    for (const p of path) {
      expect(Math.hypot(p[0], p[1])).toBeCloseTo(1, 3);
      expect(p[2]).toBeCloseTo(0.5, 9);
    }
  });

  it("refuses a zero field, a point outside the cube or a field undefined at the point", () => {
    expect(field3DData(params({ P: "0", Q: "0", R: "0" }))).toBeNull();
    expect(field3DData(params({ field: "rotation", x: 5 }))).toBeNull();
    expect(field3DData(params({ P: "1/x", Q: "y", R: "z", x: 0, y: 0.5, z: 0.5 }))).toBeNull();
  });

  it("shows the field and div and rot at the point, in Portuguese", () => {
    const scene = vectorField3D(params({ field: "rotation", x: 1, y: 0, z: 0.5 }), "", "Portuguese (Portugal)");
    const words = texts(scene);
    expect(words).toContain("F = (−y; x; 0)");
    expect(words.some((t) => t.startsWith("div F(P) = 0") && t.includes("rot F(P) = (0; 0; 2)"))).toBe(true);
  });

  it("the mascot turns the view and moves the point; the figure recompiles", () => {
    const figure = { type: "vectorField3D", params: { field: "expansion" } };
    const premade = new PremadeFigures(figure);
    expect(premade.needsParameterRecompile).toBe(true);
    const turned = new PremadeFigures(premade.mergingParameters({ view: -90, x: -1 })).compile("", "English");
    expect(turned).not.toBeNull();
    expect(turned!.parameters!.find((p) => p.name === "view")!.value).toBe(-90);
    expect(texts(turned).some((t) => t.startsWith("div F(P) = 3"))).toBe(true);
  });
});
