import { prop, part, blue, dim, white, box, ball, drum, tube, seq, pi, arc, ring } from "../sceneKit";
import type { Point } from "../types";
const O: Point = [0, 0, 0];
const X: Point = [pi / 2, 0, 0];
const Z: Point = [0, 0, -pi / 2];
export const arrow = prop("arrow", () => [part("", { kind: "arrow", from: [-0.85, 0, 0], to: [0.85, 0, 0] }, O, blue)]);
export const curved = prop("curved", () => [
  tube("", arc(0.69, pi * 1.5), 0.05, blue),
  drum("", [0.04, -0.69, 0], 0.01, 0.36, blue, Z, 0.17),
]);
export const wave = prop("wave", () => [
  tube(
    "",
    seq(49, (i) => [i / 24 - 1, 0.45 * Math.sin((i * pi) / 12), 0]),
    0.043,
    blue,
  ),
]);
export const photon = prop("photon", () => [
  tube(
    "",
    seq(49, (i) => [i / 24 - 1, 0.22 * Math.sin((i * pi) / 6), 0]),
    0.032,
    blue,
  ),
  drum("", [1, 0, 0], 0.01, 0.31, blue, Z, 0.14),
]);
export const gauge = prop("gauge", () => [
  drum("", O, 0.71, 0.18, dim, X),
  ring("", O, 0.71),
  box("needle", [0.17, 0.23, 0.12], [0.075, 0.62, 0.05], blue, [0, 0, -0.64]),
  ball("pivot", [0, 0, 0.13], 0.1),
]);
export const count = prop("count", () => [
  box("", O, [1.86, 0.94, 0.33], dim),
  ...seq(3, (i) => ring("", [i * 0.55 - 0.55, 0, 0.18], 0.19, 0.04, i === 2 ? blue : white)),
]);
export const bar = prop("bar", () => [
  box("", O, [0.45, 1.76, 0.42], dim),
  box("", [0, -0.32, 0], [0.39, 1.1, 0.37], blue),
]);
export const angle = prop("angle", () => [
  tube("", arc(0.75, 1.21), 0.045, blue),
  tube(
    "",
    [
      [1, 0, 0],
      [0, 0, 0],
      [0.35, 0.96, 0],
    ],
    0.023,
  ),
]);
export const anchor = prop("anchor", () => [
  tube(
    "",
    [
      [-0.72, -0.44, 0],
      [0.06, 0.43, 0],
      [0.83, 0.43, 0],
    ],
    0.021,
  ),
  ball("", [-0.72, -0.44, 0], 0.12, blue),
]);
