import { pi, prop, blue, dim, white, box, drum, tube, seq } from "../sceneKit";
import type { Point } from "../types";
const O: Point = [0, 0, 0];
const X: Point = [pi / 2, 0, 0];
const both = <T>(fn: (i: number) => T) => [fn(-1), fn(1)];
export const room = prop("room", () => [
  box("", [0, -0.55, 0], [1.8, 0.08, 1.55]),
  box("", [0, 0, -0.78], [1.8, 1.16, 0.08], dim),
  box("", [-0.9, 0, 0], [0.08, 1.16, 1.55], dim),
]);
export const door = prop("door", () => [
  ...both((i) => box("", [i * 0.52, 0, 0], [0.1, 1.8, 0.17])),
  box("", [0, 0.88, 0], [1.14, 0.11, 0.17]),
  box("", [-0.22, 0, 0.36], [0.92, 1.69, 0.06], "accentFaint", [0, -0.92, 0]),
]);
export const counter = prop("counter", () => [
  box("", O, [1.72, 0.92, 0.72]),
  box("", [0, 0.5, 0], [1.88, 0.12, 0.86], blue),
]);
export const shelf = prop("shelf", () => [
  ...seq(4, (i) => box("", [0, i * 0.53 - 0.8, 0], [1.65, 0.07, 0.63])),
  ...both((i) => box("", [i * 0.8, 0, 0], [0.08, 1.65, 0.63])),
]);
export const lockers = prop("lockers", () => [
  ...seq(6, (i) =>
    box("", [((i % 3) - 1) * 0.62, Math.floor(i / 3) * 0.84 - 0.42, 0], [0.57, 0.79, 0.63], i === 2 ? blue : white),
  ),
  ...seq(6, (i) => box("", [((i % 3) - 1) * 0.62, Math.floor(i / 3) * 0.84 - 0.21, 0.33], [0.24, 0.05, 0.04], dim)),
]);
export const stairs = prop("stairs", () => [
  ...seq(5, (i) => box("", [i * 0.39 - 0.8, i * 0.14 - 0.56, 0], [0.38, 0.29 * (i + 1), 0.98])),
]);
export const table = prop("table", () => [
  box("", [0, 0.4, 0], [1.8, 0.1, 1.15]),
  ...seq(4, (i) => box("", [i % 2 ? 0.76 : -0.76, -0.06, i < 2 ? 0.45 : -0.45], [0.1, 0.92, 0.1])),
]);
export const road = prop("road", () => [
  box("", O, [2, 0.05, 1], dim),
  ...seq(4, (i) => box("", [i * 0.5 - 0.75, 0.04, 0], [0.29, 0.025, 0.05])),
]);
export const bridge = prop("bridge", () => [
  box("", O, [2, 0.1, 0.8]),
  ...both((i) => box("", [i * 0.73, -0.22, 0], [0.14, 0.84, 0.83])),
  ...both((i) =>
    tube(
      "",
      [
        [-0.73, 0.21, i * 0.36],
        [0, 0.7, i * 0.36],
        [0.73, 0.21, i * 0.36],
      ],
      0.052,
      blue,
    ),
  ),
]);
export const factory = prop("factory", () => [
  box("", [0, -0.25, 0], [1.74, 1, 0.96]),
  drum("", [0.55, 0.42, 0], 0.15, 0.92),
  ...seq(3, (i) => box("", [i * 0.51 - 0.51, -0.16, 0.5], [0.32, 0.32, 0.03], blue)),
]);
export const belt = prop("belt", () => [
  ...seq(7, (i) => drum("", [i * 0.28 - 0.84, 0, 0], 0.135, 1, i === 3 ? blue : white, X)),
]);
