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
