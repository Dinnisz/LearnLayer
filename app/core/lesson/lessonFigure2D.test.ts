import { describe, expect, it } from "vitest";
import { CompiledIllustration, type Illustration } from "../illustrations/illustration";
import { applyingPremadeFigure, PremadeFigures, type PremadeFigure } from "../illustrations/premadeFigure";
import { FigureFocusRegion } from "../voice/mascotFigureFocus";
import { LessonFigure2DText, lessonFigure2D } from "./lessonFigure2D";
import { LessonRequests } from "./mascotLessonProvider";

const drawn = (premade: PremadeFigure): Illustration => {
  const built = new PremadeFigures(premade).compile("Figure", "Portuguese (Portugal)")!;
  return applyingPremadeFigure({ ...built, premade }, "Portuguese (Portugal)");
};
const gradient = drawn({
  type: "gradientDirectional",
  params: { f: "x^2*y + 3*y", x: 1, y: 2, angle: 53.13, min: -3, max: 3 },
});
const gauss = drawn({ type: "gaussTheorem", params: { rotation: 1, expansion: 2, radius: 1 } });

describe("the lesson on the app's 2D figures", () => {
  it("is told the sliders of the gradient and Gauss figures", () => {
    for (const figure of [gradient, gauss]) {
      expect(figure.parameters?.length ?? 0).toBeGreaterThan(0);
      const text = LessonFigure2DText.describe(figure)!;
      expect(text).toContain("A 2D FIGURE");
      for (const parameter of figure.parameters!) expect(text).toContain(`${parameter.name}`);
    }
    expect(LessonFigure2DText.describe({ ...gradient, premade: null })).toBeNull();
  });

  it("sets a slider inside its range, and only then", () => {
    const parameter = gradient.parameters![0]!;
    const inside = (parameter.min + parameter.max) / 2;
    const asked = lessonFigure2D(
      [{ op: "point", on: "figure", label: `${parameter.name}=${inside}` }],
      gradient.parameters!,
    );
    expect(asked).toEqual({ values: { [parameter.name]: inside }, focus: null });
    const outside = lessonFigure2D(
      [{ op: "point", on: "figure", label: `${parameter.name}=${parameter.max + 100}` }],
      gradient.parameters!,
    );
    expect(outside).toEqual({ values: {}, focus: null });
    expect(lessonFigure2D([{ op: "point", on: "figure", label: "nothing=1" }], gradient.parameters!)).toEqual({
      values: {},
      focus: null,
    });
    // A show elsewhere is not the figure's.
    expect(lessonFigure2D([{ op: "circle", on: "statement", label: "P" }], gradient.parameters!)).toBeNull();
  });

  it("reads several settings and a decimal comma", () => {
    const [a, b] = gauss.parameters!;
    const label = `${a!.name}=${String(a!.min).replace(".", ",")}, ${b!.name}=${b!.max}`;
    expect(lessonFigure2D([{ op: "point", on: "figure", label }], gauss.parameters!)!.values).toEqual({
      [a!.name]: a!.min,
      [b!.name]: b!.max,
    });
  });

  it("recompiles the figure with the beat's value, as the student's slider does", () => {
    const parameter = gauss.parameters!.find((candidate) => candidate.name === "radius") ?? gauss.parameters![0]!;
    const premade = gauss.premade as PremadeFigure;
    const merged = new PremadeFigures(premade).mergingParameters({ [parameter.name]: parameter.max });
    const built = new PremadeFigures(merged).compile("Figure", "Portuguese (Portugal)");
    expect(built && new CompiledIllustration(built).isDrawable).toBe(true);
  });

  it("looks at a label written on the figure", () => {
    const compiled = new CompiledIllustration(gradient);
    const label = gradient.elements.find((element) => element.kind === "label" && typeof element.text === "string");
    expect(label).toBeDefined();
    expect(FigureFocusRegion.labelled(compiled, String(label!.text))).not.toBeNull();
    expect(FigureFocusRegion.labelled(compiled, "no such label here")).toBeNull();
    expect(lessonFigure2D([{ op: "point", on: "figure", label: "∇f" }], gradient.parameters!)).toEqual({
      values: {},
      focus: "∇f",
    });
  });

  it("goes in the lesson's request only without a 3D figure", () => {
    const request = {
      doubt: null,
      questionText: "Calcula o gradiente de f no ponto P.",
      optionLines: {},
      optionLetters: [],
      subject: "Matemática",
      work: null,
      solutionTexts: [],
      language: "pt" as const,
      needsStrongModel: false,
      correctOption: null,
    };
    expect(LessonRequests.userText({ ...request, figure2D: "\n\nA 2D FIGURE x" })).toContain("A 2D FIGURE x");
    expect(LessonRequests.userText({ ...request, figure2D: "\n\nA 2D FIGURE x", figure3D: "a solid" })).not.toContain(
      "A 2D FIGURE",
    );
  });
});
