import { describe, expect, it } from "vitest";
import { ComplexFigures, timesArgument } from "./complexFigure";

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
