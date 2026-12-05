import { expect, it } from "vitest";
import { figureAnswerAgrees } from "./figureAnswerCheck";
it("compares labelled answers including punctuation and decimal commas", () => {
  const figure = { type: "gradientDirectional", params: { f: "x^2+3*y^2", x: 1, y: 1, angle: 0 } };
  expect(figureAnswerAgrees(figure, "Dᵤf = 2.")).toBe(true);
  expect(figureAnswerAgrees(figure, "Dᵤf = 2,0.")).toBe(true);
  expect(figureAnswerAgrees(figure, "Dᵤf = 9.")).toBe(false);
  expect(figureAnswerAgrees(figure, "O ponto é (1,1).")).toBeNull();
  expect(figureAnswerAgrees({ type: "gaussTheorem", params: { expansion: 1, radius: 1 } }, "fluxo = 4*π.")).toBe(true);
});
it("compares the surface figure's circulation or flux, and Green on a polygon", () => {
  const stokes = {
    type: "surfaceFlux",
    params: { field: "rotation", mode: "stokes", surface: "paraboloid", c: 4, k: -1, bound: 0 },
  };
  expect(figureAnswerAgrees(stokes, "circulação = 8π.")).toBe(true);
  expect(figureAnswerAgrees(stokes, "circulação = 4π.")).toBe(false);
  const gauss = { type: "surfaceFlux", params: { P: "x^2", Q: "y^2", R: "z^2", mode: "gauss", surface: "box" } };
  expect(figureAnswerAgrees(gauss, "fluxo = 3")).toBe(true);
  const green = { type: "greenTheorem", params: { P: "-y", Q: "x", region: "rectangle", x0: 0, x1: 2, y0: 0, y1: 1 } };
  expect(figureAnswerAgrees(green, "circulação = 4")).toBe(true);
  expect(figureAnswerAgrees(green, "circulação = 2")).toBe(false);
});
