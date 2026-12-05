// Mac report D, point 7: on the unit circle for cos(2π/3), «cos» stood on the positive x half-axis (the Swift app's
// half angle) and nothing showed the cosine's −1/2. The cosine is drawn on the x-axis and labelled at its middle.

import { describe, expect, it } from "vitest";
import { evaluate, parseExpression } from "../math/expression";
import { compileTemplate, type IllustrationTemplate } from "./illustrationTemplate";

function labelX(angle: string): { label: number; centre: number; segment: boolean } {
  const template = { kind: "unitCircle", angles: [{ value: angle }], showSinCos: true } as IllustrationTemplate;
  const { elements } = compileTemplate(template, "English");
  const circle = elements.find((element) => element.kind === "circle")!;
  const centre = Number(circle.x);
  const cos = elements.find((element) => element.kind === "label" && element.text === "cos")!;
  const segment = elements.some(
    (element) =>
      element.kind === "line" &&
      !element.dashed &&
      String(element.y) === String(circle.y) &&
      String(element.y2) === String(circle.y) &&
      element.color === "second",
  );
  return { label: evaluate(parseExpression(String(cos.x)), {}), centre, segment };
}

describe("the unit circle's cosine", () => {
  it("is labelled on the side of the cosine's sign, on a segment of the x-axis", () => {
    const obtuse = labelX("2*pi/3");
    expect(obtuse.label).toBeLessThan(obtuse.centre);
    expect(obtuse.segment).toBe(true);
    const acute = labelX("pi/4");
    expect(acute.label).toBeGreaterThan(acute.centre);
  });
});
