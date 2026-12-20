import { prop, part, blue, dim, white, box, ball, drum, tube, seq, pi, ring } from "../sceneKit";
import type { Point } from "../types";
const O: Point = [0, 0, 0];
const X: Point = [pi / 2, 0, 0];
const both = <T>(fn: (i: number) => T) => [fn(-1), fn(1)];
export const landscape = prop("landscape", (o) => [
  part(
    "",
    {
      kind: "surface",
      extent: [-1, 1, -1, 1],
      heights: o.heights ?? seq(17, (i) => seq(17, (j) => 0.47 * Math.sin(i / 3) * Math.cos(j / 4))),
    },
    O,
    "accentFaint",
  ),
]);
export const contours = prop("contours", () => [
  ...seq(4, (i) => ring("", [0, i * 0.23 - 0.35, 0], 0.92 - i * 0.21, 0.025, i === 3 ? blue : white, X)),
]);
export const grid = prop("grid", () => [
  ...seq(7, (i) =>
    tube(
      "",
      [
        [-1, 0, i / 3 - 1],
        [0, -0.35, i / 3 - 1],
        [1, 0, i / 3 - 1],
      ],
      0.017,
    ),
  ),
  ...seq(7, (i) =>
    tube(
      "",
      [
        [i / 3 - 1, -0.35 * (1 - ((i - 3) / 3) ** 2), -1],
        [i / 3 - 1, -0.35 * (1 - ((i - 3) / 3) ** 2), 1],
      ],
      0.017,
    ),
  ),
]);
export const hoop = prop("hoop", () => [
  ring("", O, 0.85, 0.068, white, [0.76, 0, 0]),
  ...seq(5, (i) => {
    const x = (i - 2) * 0.28,
      y = Math.sqrt(0.72 - x * x);
    return tube(
      "",
      [
        [x, -0.73 * y, -0.69 * y],
        [x, 0.73 * y, 0.69 * y],
      ],
      0.015,
      dim,
    );
  }),
]);
export const graph = prop("graph", () => [
  tube(
    "",
    [
      [-0.82, 0, 0],
      [0, 0.66, 0],
      [0.82, 0, 0],
      [0, -0.66, 0],
      [-0.82, 0, 0],
    ],
    0.036,
  ),
  ...seq(4, (i) =>
    ball("", [0.82 * Math.cos((i * pi) / 2), 0.66 * Math.sin((i * pi) / 2), 0], 0.17, i === 0 ? blue : white),
  ),
]);
export const river = prop("river", () => [
  box("", O, [2, 0.06, 1.4], "accentFaint"),
  ...both((i) => box("", [0, 0.08, i * 0.72], [2, 0.19, 0.1])),
  ...both((i) => part("", { kind: "arrow", from: [-0.62, 0.1, 0.31 * i], to: [0.62, 0.1, 0.31 * i] }, O, "line")),
]);
export const plane = prop("plane", () => [
  box("", [0, -0.41, 0], [1.8, 0.05, 1.68], dim),
  ball("", [0, 0.48, 0], 0.36),
  drum("", [0, -0.36, 0], 0.39, 0.03, "accentFaint"),
]);
export const rim = prop("rim", () => [ring("", O, 1, 0.028)]);
/** A rubber band with real thickness: scaled down in height and depth, its strands thin as it stretches. */
export const band = prop("band", () => [ring("", O, 1, 0.14, blue)]);
