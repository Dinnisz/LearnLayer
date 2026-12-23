import { prop, part, blue, dim, white, box, ball, drum, tube, seq, pi, ring } from "../sceneKit";
import type { Point } from "../types";
const O: Point = [0, 0, 0];
const X: Point = [pi / 2, 0, 0];
const both = <T>(fn: (i: number) => T) => [fn(-1), fn(1)];
export const person = prop("person", (o) => [
  part("", { kind: "person", height: o.height ?? 1, width: o.width ?? 1, pose: o.pose ?? "stand" }),
]);
export const group = prop("group", () => [
  ...seq(3, (i) =>
    part(
      "",
      { kind: "person", height: [0.92, 1.08, 0.98][i], width: [1.06, 0.96, 1][i], pose: i === 1 ? "walk" : "stand" },
      [(i - 1) * 0.72, 0, i === 1 ? 0.16 : 0],
      i === 1 ? blue : white,
    ),
  ),
]);
export const coin = prop("coin", () => [
  drum("", O, 0.75, 0.19, white, X),
  ...both((i) => ring("", [0, 0, i * 0.098], 0.64, 0.032)),
  ...seq(36, (i) =>
    box("", [0.75 * Math.cos((i * pi) / 18), 0.75 * Math.sin((i * pi) / 18), 0], [0.037, 0.04, 0.16], white, [
      0,
      0,
      (i * pi) / 18,
    ]),
  ),
  ring("", [0, 0, 0.108], 0.28, 0.051, blue),
  box("", [0, 0, 0.13], [0.066, 0.85, 0.042], blue, [0, 0, -0.28]),
]);
export const card = prop("card", () => [
  box("", O, [1, 1.52, 0.04]),
  box("", [0, 0, 0.04], [0.38, 0.38, 0.03], blue, [0, 0, pi / 4]),
]);
export const plate = prop("plate", () => [
  drum("", O, 0.82, 0.16, white, undefined, 0.57),
  ring("", [0, 0.08, 0], 0.8, 0.04, white, X),
]);
export const marble = prop("marble", () => [ball("", O, 0.56, dim), ring("", O, 0.47, 0.09, blue, [0.7, 0.4, 0])]);
export const bag = prop("bag", () => [
  part("", {
    kind: "profile",
    folds: 7,
    points: [
      [0, -0.82],
      [0.42, -0.8],
      [0.59, -0.71],
      [0.68, -0.46],
      [0.64, -0.18],
      [0.52, 0.1],
      [0.28, 0.38],
      [0.16, 0.52],
      [0.24, 0.66],
      [0.39, 0.86],
      [0.27, 0.88],
      [0.12, 0.64],
      [0, 0.53],
    ],
  }),
  ring("", [0, 0.49, 0], 0.208, 0.055, blue, X),
  ball("knot", [0, 0.48, 0.235], 0.09, blue),
  ...both((i) =>
    tube(
      "",
      [
        [0, 0.48, 0.24],
        [0.24 * i, 0.55, 0.3],
        [0.3 * i, 0.43, 0.32],
        [0.07 * i, 0.48, 0.3],
        [0.15 * i, 0.12, 0.58],
      ],
      0.032,
      blue,
    ),
  ),
]);
export const balloon = prop("balloon", () => [
  ball("", [0, 0.29, 0], 0.58, "accentFaint"),
  drum("", [0, -0.21, 0], 0.4, 0.45, blue, undefined, 0.05),
  tube(
    "",
    [
      [0, -0.42, 0],
      [0.1, -0.68, 0],
      [0, -0.99, 0],
    ],
    0.015,
  ),
]);
export const key = prop("key", () => [
  ring("", [-0.57, 0.08, 0], 0.37, 0.1),
  box("", [0.37, 0.08, 0], [1.18, 0.16, 0.15]),
  ...both((i) => box("", [0.69 + i * 0.16, -0.1, 0], [0.14, 0.31, 0.15])),
]);
export const lock = prop("lock", () => [
  box("", [0, -0.22, 0], [1.3, 1, 0.6]),
  ring("", [0, 0.35, 0], 0.44, 0.1),
  ball("", [0, -0.14, 0.32], 0.14, blue),
  box("", [0, -0.32, 0.32], [0.1, 0.31, 0.05], blue),
]);
