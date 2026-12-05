import { describe, expect, it } from "vitest";
import { Params } from "./figureCanvas";
import { changeOfVariables, jacobianAt, jacobianData, jacobianMap } from "./jacobian";
import { PremadeFigures } from "../premadeFigure";

const params = (values: Record<string, string | number>) => new Params({ type: "jacobianMap", params: values });
const texts = (scene: { elements: { kind: string; text?: string | null }[] } | null) =>
  (scene?.elements ?? []).filter((e) => e.kind === "label").map((e) => e.text ?? "");

describe("Jacobian of a change of variables", () => {
  it("finds |J| = r for polar coordinates, −2 for x = u+v, y = u−v and ab for the ellipse", () => {
    const polar = changeOfVariables(params({ map: "polar" }))!;
    expect(jacobianAt(polar.map, 1.7, 0.4)!.determinant).toBeCloseTo(1.7, 6);
    const linear = changeOfVariables(params({ map: "linear" }))!;
    expect(jacobianAt(linear.map, 3, -1)!.determinant).toBeCloseTo(-2, 6);
    const ellipse = changeOfVariables(params({ map: "ellipse", a: 3, b: 0.5 }))!;
    expect(jacobianAt(ellipse.map, 0.2, 0.9)!.determinant).toBeCloseTo(1.5, 6);
  });

  it("reads any map in u and v and refuses other variables or unknown names", () => {
    const square = changeOfVariables(params({ x: "u^2-v^2", y: "2*u*v" }))!;
    // J = 4(u² + v²)
    expect(jacobianAt(square.map, 1, 0.5)!.determinant).toBeCloseTo(5, 5);
    expect(changeOfVariables(params({ x: "u+t", y: "v" }))).toBeNull();
    expect(changeOfVariables(params({ map: "spherical" }))).toBeNull();
  });

  it("the image of a small rectangle has area close to |J| Δu Δv", () => {
    const d = jacobianData(params({ map: "polar", u0: 2, v0: 0.3, du: 0.1, dv: 0.1 }))!;
    // Exact: (r2² − r1²)/2 · Δθ
    expect(d.imageArea).toBeCloseTo(((2.1 ** 2 - 4) / 2) * 0.1, 3);
    expect(d.estimate / d.imageArea).toBeCloseTo(1, 2);
  });

  it("refuses a map that collapses the rectangle or is undefined there", () => {
    expect(jacobianData(params({ x: "u+v", y: "u+v" }))).toBeNull();
    expect(jacobianData(params({ x: "sqrt(u)", y: "v", u0: -2 }))).toBeNull();
    expect(jacobianData(params({ map: "polar", u0: -1 }))).toBeNull();
  });

  it("writes J, the area and the change of the integral, in Portuguese", () => {
    const scene = jacobianMap(
      params({ map: "polar", u0: 1.5, v0: 0.6, du: 0.5, dv: 0.4 }),
      "",
      "Portuguese (Portugal)",
    );
    const words = texts(scene);
    expect(words.some((t) => t.startsWith("J = r = 1,75") && t.includes("área"))).toBe(true);
    expect(words).toContain("∬ f(x, y) dx dy = ∬ f·|J| dr dθ");
    expect(words).toContain("x = r cos θ · y = r sin θ");
    expect(words).toContain("∂/∂r");
  });

  it("the mascot can move the point and the rectangle; the figure recompiles", () => {
    const figure = { type: "jacobianMap", params: { map: "ellipse", a: 2, b: 1 } };
    const premade = new PremadeFigures(figure);
    expect(premade.needsParameterRecompile).toBe(true);
    const moved = new PremadeFigures(premade.mergingParameters({ u0: -1, a: 3 })).compile("", "English");
    expect(moved).not.toBeNull();
    expect(moved!.parameters!.find((p) => p.name === "a")!.value).toBe(3);
    expect(texts(moved).some((t) => t.startsWith("J = ab = 3"))).toBe(true);
  });
});
