import { describe, expect, it } from "vitest";
import { answerComplexValues, ComplexFigures, timesArgument } from "./complexFigure";

// MatA 2026 item 11, as the strong model answered it live (2026-11-24): w = e^{i5π/3}, z² = w.
const w = {
  name: "w",
  pointName: null,
  modulus: 1,
  argument: (5 * Math.PI) / 3,
  modulusText: "1",
  argumentText: "5π/3",
  power: null,
  resultModulus: null,
  resultArgument: null,
};
const asks = "Determinar as soluções de z² = w, com w = (−√3 + i³⁷)/(2e^{i(−5π/6)}), na forma a + bi.";
const answer = "z = −√3/2 + (1/2)i  ou  z = √3/2 − (1/2)i";

describe("an item that asks for the roots of zⁿ = w", () => {
  it("is seen in what it asks, with the number drawn on the right", () => {
    expect(ComplexFigures.rootsAsked(w, asks)).toBe(2);
    expect(ComplexFigures.rootsAsked(w, "Resolva z^3 = w em ℂ")).toBe(3);
    expect(ComplexFigures.rootsAsked(w, "Calcule w²")).toBeNull();
    expect(ComplexFigures.rootsAsked({ ...w, name: "z" }, asks)).toBeNull();
    expect(ComplexFigures.rootsAsked({ ...w, power: 2 }, asks)).toBeNull();
  });

  it("reads an answer's complex numbers", () => {
    const values = answerComplexValues(answer)!;
    expect(values).toHaveLength(2);
    expect(values[0]!.x).toBeCloseTo(-Math.sqrt(3) / 2);
    expect(values[0]!.y).toBeCloseTo(0.5);
    expect(values[1]!.x).toBeCloseTo(Math.sqrt(3) / 2);
    expect(values[1]!.y).toBeCloseTo(-0.5);
    expect(answerComplexValues("z = 1 + i ou z = −1 − i")).toEqual([
      { x: 1, y: 1 },
      { x: -1, y: -1 },
    ]);
    expect(answerComplexValues("Não tem solução")).toBeNull();
  });

  it("draws w and its roots, never w², when the answer is those roots", () => {
    const drawing = ComplexFigures.rootsIllustration(w, 2, answer, "Raízes", "pt-PT");
    expect(drawing).not.toBeNull();
    const labels = drawing!.elements.filter((element) => element.kind === "label" || element.kind === "point");
    const texts = labels.map((element) => element.text);
    expect(texts).toContain("z₀");
    expect(texts).toContain("z₁");
    expect(texts.some((text) => text?.includes("w²"))).toBe(false);
  });

  it("draws nothing when the answer is not those roots", () => {
    // The first, wrong answer of the live test took w = 1: z = ±1.
    expect(ComplexFigures.rootsIllustration(w, 2, "z = 1 ou z = −1", "Raízes", "pt-PT")).toBeNull();
    expect(ComplexFigures.rootsIllustration(w, 2, "z = 1 + i ou z = −1 − i", "Raízes", "pt-PT")).toBeNull();
  });
});

describe("the power's argument on the complex figure", () => {
  it("multiplies a written argument, never puts the number next to it", () => {
    // 2 × 5π/3 read «25π/3» (MatA 2026 item 11, live test 2026-11-24).
    expect(timesArgument(2, "5π/3")).toBe("10π/3");
    expect(timesArgument(2, "π/6")).toBe("π/3");
    expect(timesArgument(3, "π/6")).toBe("π/2");
    expect(timesArgument(2, "π")).toBe("2π");
    expect(timesArgument(2, "−π/4")).toBe("−π/2");
    expect(timesArgument(2, "θ")).toBe("2θ");
    expect(timesArgument(2, "θ + π")).toBe("2(θ + π)");
    expect(timesArgument(2, "0,5")).toBe("2(0,5)");
  });

  it("labels the drawn power with the multiplied argument", () => {
    const figure = {
      name: "w",
      pointName: null,
      modulus: 1,
      argument: (5 * Math.PI) / 3,
      modulusText: "1",
      argumentText: "5π/3",
      power: 2,
      resultModulus: null,
      resultArgument: null,
    };
    const drawing = ComplexFigures.illustration(figure, [], "Raízes", "pt-PT");
    const labels = drawing!.elements.filter((element) => element.kind === "label").map((element) => element.text);
    expect(labels).toContain("10π/3");
    expect(labels).not.toContain("25π/3");
  });
});
