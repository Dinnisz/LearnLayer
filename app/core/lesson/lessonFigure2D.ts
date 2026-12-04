// A Windows addition (not in the Mac app): the lesson («Explica-me») working with one of the app's own 2D figures
// that recompile from their sliders (gradient and directional derivative, Lagrange, Green, Stokes, Gauss, and the
// other premade figures with sliders). The lesson is told the figure's sliders; a beat may set one to a value, or point
// at a label written on the figure, while it is said. Only numbers inside a slider's range are used, so the figure the
// student sees is always one the app computed and checked. A value set stays until the lesson sets another; the end of
// the lesson (or the mascot stopping) puts the exercise's own values back (Dinis, 2026-11-27).

import type { Illustration, IllustrationParameter } from "../illustrations/illustration";
import type { LessonShow } from "./mascotLesson";

/** What a beat asks of the 2D figure: sliders set while it is said, and a label written on the figure to look at. */
export interface LessonFigure2D {
  values: Record<string, number>;
  focus: string | null;
}

/** The marker of a show on the 2D figure: `{"op": "point", "on": "figure", "label": …}`. */
export const figure2DTarget = "figure";

export const LessonFigure2DText = {
  /** The figure as the lesson is told about it; null when it has no slider to work with. */
  describe(illustration: Illustration | null): string | null {
    const parameters = illustration?.parameters ?? [];
    if (!illustration?.premade || parameters.length === 0) return null;
    const sliders = parameters
      .map((parameter) => {
        const label = parameter.label?.trim();
        return `${parameter.name}${label && label !== parameter.name ? ` (${label})` : ""}: now ${round(parameter.value)}, from ${round(parameter.min)} to ${round(parameter.max)}`;
      })
      .join("; ");
    const title = illustration.title.trim();
    return (
      `\n\nA 2D FIGURE of this question is on screen beside the solution, computed and checked by the app` +
      `${title ? ` ("${title}")` : ""}. Its sliders: ${sliders}.\n` +
      `To use it in a beat, add a show {"op": "point", "on": "figure", "label": …}: "label" is "name=value" to set a ` +
      `slider from that beat on (several as "a=1,b=2"), so the student sees what changes; it keeps that value until ` +
      `you set another, and the exercise's values come back when the lesson ends; or a word or symbol ` +
      `written on the figure to look at it; or null for the whole figure. A value outside its slider's range is not ` +
      `used. Use it ONLY where moving a value or looking at the figure explains something the steps cannot (how the ` +
      `directional derivative changes with the direction, where the gradients are parallel, how the flux grows with ` +
      `the radius): usually 1 to 3 beats. The other beats leave the figure alone.`
    );
  },
};

/** The beat's request to the 2D figure, checked against its sliders; null when the beat has none. */
export function lessonFigure2D(
  shows: readonly LessonShow[],
  parameters: readonly IllustrationParameter[],
): LessonFigure2D | null {
  const onFigure = shows.filter((show) => show.on === figure2DTarget);
  if (onFigure.length === 0) return null;
  const values: Record<string, number> = {};
  let focus: string | null = null;
  for (const show of onFigure) {
    const label = (show.label ?? "").trim();
    const settings = label
      .split(/;|,(?=\s*[A-Za-z_])/)
      .map((piece) => /^\s*([A-Za-z_][\w]*)\s*=\s*(-?\d+(?:[.,]\d+)?)\s*$/.exec(piece));
    if (label !== "" && settings.every((match) => match !== null)) {
      for (const match of settings) {
        const parameter = parameters.find((candidate) => candidate.name === match![1]);
        const value = Number(match![2]!.replace(",", "."));
        if (parameter && Number.isFinite(value) && value >= parameter.min && value <= parameter.max)
          values[parameter.name] = value;
      }
    } else if (label !== "" && focus === null) focus = label;
  }
  return { values, focus };
}

const round = (value: number) => Number(value.toPrecision(4));
