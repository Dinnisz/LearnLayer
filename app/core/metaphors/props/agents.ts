import { prop, blue, dim, white, box, ball, drum, tube, seq, pi, ring } from "../sceneKit";
import type { Point } from "../types";
const O: Point = [0, 0, 0];
const X: Point = [pi / 2, 0, 0];
const both = <T>(fn: (i: number) => T) => [fn(-1), fn(1)];
export const person = prop("person", () => [drum("", [0, -0.27, 0], 0.36, 1), ball("head", [0, 0.61, 0], 0.32)]);
export const group = prop("group", () => [
  ...seq(3, (i) => drum("", [i * 0.68 - 0.68, -0.22, (i % 2) * 0.5], 0.26, 0.75)),
  ...seq(3, (i) => ball("", [i * 0.68 - 0.68, 0.46, (i % 2) * 0.5], 0.24)),
]);
export const coin = prop("coin", () => [drum("", O, 0.62, 0.11, white, X), ring("", [0, 0, 0.06], 0.47, 0.04, blue)]);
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
  ball("", [0, -0.19, 0], 0.64),
  drum("", [0, 0.48, 0], 0.4, 0.37, white, undefined, 0.15),
  ring("", [0, 0.4, 0], 0.25, 0.06, blue, X),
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
