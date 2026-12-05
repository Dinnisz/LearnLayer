// A Windows addition (not in the Mac app): the lesson («Explica-me») moving the solution's curve. The student no
// longer drags the graph (Dinis, 2026-11-27): only the mascot changes its parameter or the end of its shaded area,
// from the beat that asks for it, to show what changes. Only values inside the parameter's range (and the graph's
// domain) are used; a value set stays until the mascot sets another, and the end of the lesson (or the mascot stopping)
// puts the exercise's own values back.

import { Graphs, type Graph } from "../illustrations/graph";
import type { LessonShow } from "./mascotLesson";

/** What a beat asks of the curve: its parameter, the end of its shaded area, or both; null leaves it as it is. */
export interface LessonGraph {
  parameter: number | null;
  areaEnd: number | null;
}

/** The marker of a show on the curve. A show with a `point` rings it (`LessonShows.isOnGraph`); a `label` moves it. */
export const graphTarget = "graph";

/** The name a beat gives the end of the shaded area. */
export const areaEndName = "end";

export const LessonGraphText = {
  /** The curve as the lesson is told about it; null when nothing on it can move. */
  describe(graph: Graph | null): string | null {
    if (!graph) return null;
    const parameter = Graphs.draggableParameter(graph);
    const area = graph.area?.draggableBound === true ? graph.area : null;
    if (!parameter && !area) return null;
    const movable = [
      ...(parameter
        ? [`${parameter.name}: now ${round(parameter.value)}, from ${round(parameter.min)} to ${round(parameter.max)}`]
        : []),
      ...(area
        ? [
            `${areaEndName} (the end of the shaded area, from ${graph.variable} = ${round(area.from)}): now ${round(area.to)}, from ${round(graph.xMin)} to ${round(graph.xMax)}`,
          ]
        : []),
    ].join("; ");
    return (
      `\n\nA GRAPH of this question is on screen beside the solution: ${graph.yLabel} against ${graph.xLabel}, ` +
      `y = ${graph.expression}, drawn and checked by the app. The student cannot move it; only you can. What you can ` +
      `move: ${movable}.\n` +
      `To move it in a beat, add a show {"op": "point", "on": "graph", "label": "name=value"} (both as ` +
      `"${parameter?.name ?? areaEndName}=1,${areaEndName}=2"): the graph glides to that value as the beat is said, ` +
      `so the student sees what changes, and keeps it until you set another; the exercise's values come back when ` +
      `the lesson ends. A value outside its range ` +
      `is not used. Use it ONLY where moving the graph explains something the steps cannot (what the parameter does ` +
      `to the curve, how the area grows): usually 1 to 3 beats. The other beats leave the graph alone.`
    );
  },
};

/** The beat's request to the curve, checked against its ranges; null when the beat moves nothing on it. */
export function lessonGraph(shows: readonly LessonShow[], graph: Graph | null): LessonGraph | null {
  if (!graph) return null;
  const parameter = Graphs.draggableParameter(graph);
  const area = graph.area?.draggableBound === true;
  let movedParameter: number | null = null;
  let movedEnd: number | null = null;
  for (const show of shows) {
    if (show.on !== graphTarget) continue;
    const label = (show.label ?? "").trim();
    if (label === "") continue;
    for (const piece of label.split(/;|,(?=\s*[A-Za-z_])/)) {
      const match = /^\s*([A-Za-z_][\w]*)\s*=\s*(-?\d+(?:[.,]\d+)?)\s*$/.exec(piece);
      if (!match) continue;
      const value = Number(match[2]!.replace(",", "."));
      if (!Number.isFinite(value)) continue;
      if (parameter && match[1] === parameter.name && value >= parameter.min && value <= parameter.max)
        movedParameter = value;
      else if (area && match[1] === areaEndName && value >= graph.xMin && value <= graph.xMax) movedEnd = value;
    }
  }
  return movedParameter === null && movedEnd === null ? null : { parameter: movedParameter, areaEnd: movedEnd };
}

/** A show that only moves the curve: no mark of its own on the page. */
export const movesGraph = (show: LessonShow) => show.on === graphTarget && (show.label ?? "").trim() !== "";

const round = (value: number) => Number(value.toPrecision(4));
