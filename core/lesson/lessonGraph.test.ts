import { describe, expect, it } from "vitest";
import type { Graph } from "../illustrations/graph";
import { LessonGraphText, lessonGraph, movesGraph } from "./lessonGraph";
import { LessonRequests, type LessonRequest } from "./mascotLessonProvider";

const graph: Graph = {
  xLabel: "t",
  yLabel: "x",
  variable: "t",
  expression: "a*t^2",
  xMin: 0,
  xMax: 5,
  parameters: [{ name: "a", value: 2, min: 0.5, max: 4 }],
  draggable: "a",
  area: { from: 0, to: 3, draggableBound: true },
  showsCar: false,
  marks: [],
  curveStep: null,
};

describe("the lesson moving the solution's curve", () => {
  it("is told what it can move, and nothing for a still curve", () => {
    const text = LessonGraphText.describe(graph)!;
    expect(text).toContain("A GRAPH");
    expect(text).toContain("a: now 2, from 0.5 to 4");
    expect(text).toContain("end (the end of the shaded area");
    expect(LessonGraphText.describe({ ...graph, draggable: null, area: null })).toBeNull();
    expect(LessonGraphText.describe(null)).toBeNull();
  });

  it("moves the parameter and the area's end inside their ranges only", () => {
    expect(lessonGraph([{ op: "point", on: "graph", label: "a=3" }], graph)).toEqual({ parameter: 3, areaEnd: null });
    expect(lessonGraph([{ op: "point", on: "graph", label: "a=1,5; end=4" }], graph)).toEqual({
      parameter: 1.5,
      areaEnd: 4,
    });
    expect(lessonGraph([{ op: "point", on: "graph", label: "a=40" }], graph)).toBeNull();
    expect(lessonGraph([{ op: "point", on: "graph", label: "end=9" }], graph)).toBeNull();
    expect(lessonGraph([{ op: "point", on: "graph", label: "b=1" }], graph)).toBeNull();
    // A ring on the graph, or a show elsewhere, leaves the curve as it is.
    expect(lessonGraph([{ op: "point", on: "graph", point: { x: 1, y: 2 } }], graph)).toBeNull();
    expect(lessonGraph([{ op: "point", on: "figure", label: "a=3" }], graph)).toBeNull();
    expect(lessonGraph([{ op: "point", on: "graph", label: "end=4" }], { ...graph, area: null })).toBeNull();
  });

  it("marks only a show that moves the curve as the graph's own", () => {
    expect(movesGraph({ op: "point", on: "graph", label: "a=3" })).toBe(true);
    expect(movesGraph({ op: "point", on: "graph", point: { x: 1, y: 1 } })).toBe(false);
    expect(movesGraph({ op: "circle", on: "statement", label: "a" })).toBe(false);
  });

  it("goes in the lesson's request and its key only when there is a curve to move", async () => {
    const request: LessonRequest = {
      doubt: null,
      questionText: "Q",
      optionLines: {},
      optionLetters: [],
      subject: null,
      work: "Step 1: x",
      solutionTexts: [],
      language: "pt",
      needsStrongModel: false,
      correctOption: null,
    };
    const moving = { ...request, graph: LessonGraphText.describe(graph) };
    expect(LessonRequests.userText(moving)).toContain("A GRAPH");
    expect(LessonRequests.userText(request)).not.toContain("A GRAPH");
    expect(await LessonRequests.key(moving)).not.toEqual(await LessonRequests.key(request));
    expect(await LessonRequests.key({ ...request, graph: null })).toEqual(await LessonRequests.key(request));
  });
});
