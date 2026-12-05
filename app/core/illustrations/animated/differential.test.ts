import { describe, expect, it } from "vitest";
import { Params } from "./figureCanvas";
import { differentialData } from "./differential";
import { PremadeFigures } from "../premadeFigure";
describe("contour differential overlays", () => {
  it("normalizes direction and computes a signed derivative", () => {
    const d = differentialData(
      new Params({ type: "gradientDirectional", params: { f: "x^2+3*y^2", x: 1, y: 2, angle: 90 } }),
    );
    expect(d?.grad).toEqual({ x: 2, y: 12 });
    expect(d?.derivative).toBeCloseTo(12);
  });
  it("only asserts Lagrange parallelism at a regular feasible point", () => {
    const fig = new PremadeFigures({ type: "lagrange", params: { f: "x+y", g: "x^2+y^2", c: 2, x: 1, y: 1 } });
    expect(fig.compile("Lagrange", "Portuguese")?.elements.some((e) => e.text?.includes("λ = 0,5"))).toBe(true);
    const moved = new PremadeFigures(fig.mergingParameters({ y: 0 })).compile("", "English");
    expect(moved?.elements.some((e) => e.text?.includes("λ ="))).toBe(false);
  });
  it("rejects executable input and undefined derivatives", () => {
    for (const f of ["alert(1)", "1/(x-x)"])
      expect(differentialData(new Params({ type: "gradientDirectional", params: { f } }))).toBeNull();
  });
});
