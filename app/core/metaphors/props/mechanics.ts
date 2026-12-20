import { prop, part, blue, dim, white, box, ball, drum, tube, seq, pi, arc, ring } from "../sceneKit";
import type { Point } from "../types";
const O: Point = [0, 0, 0];
const X: Point = [pi / 2, 0, 0];
const both = <T>(fn: (i: number) => T) => [fn(-1), fn(1)];
export const spring = prop("spring", (o) => [
  tube(
    "",
    o.path ??
      seq(161, (i) => [
        i / 80 - 1,
        0.38 * Math.cos((i * pi * (o.coils ?? 5)) / 80),
        0.38 * Math.sin((i * pi * (o.coils ?? 5)) / 80),
      ]),
    0.055,
  ),
  ...both((i) => drum("", [i * 1.04, 0, 0], 0.45, 0.09, white, [0, 0, pi / 2])),
]);
export const sphere = prop("sphere", (o) => [ball("", O, o.radius ?? 0.68, blue)]);
export const disc = prop("disc", () => [drum("", O, 0.8, 0.2)]);
export const ramp = prop("ramp", () => [
  box("", O, [2, 0.14, 1], white, [0, 0, 0.42]),
  box("", [0.82, -0.05, 0], [0.1, 0.82, 1], dim),
]);
export const wheel = prop("wheel", () => [
  ring("", O, 0.85, 0.085),
  ...seq(4, (i) => box("", O, [1.65, 0.042, 0.04], white, [0, 0, (i * pi) / 4])),
  ball("hub", O, 0.12, blue),
]);
export const gear = prop("gear", () => [
  ring("", O, 0.49, 0.21),
  ...seq(10, (i) =>
    box("", [0.72 * Math.cos((i * pi) / 5), 0.72 * Math.sin((i * pi) / 5), 0], [0.3, 0.21, 0.23], white, [
      0,
      0,
      (i * pi) / 5,
    ]),
  ),
]);
export const pulley = prop("pulley", () => [
  drum("", O, 0.5, 0.28, white, X),
  tube("", [[-0.51, -0.85, 0], ...arc(0.51, pi).reverse(), [0.51, -0.85, 0]], 0.04, blue),
]);
export const thread = prop("thread", (o) => [
  tube(
    "",
    o.path ?? [
      [-1, 0.3, 0],
      [0, -0.3, 0],
      [1, 0.3, 0],
    ],
    0.024,
  ),
]);
export const cart = prop("cart", () => [
  box("", O, [1.7, 0.58, 1]),
  ...both((i) => drum("", [i * 0.55, -0.32, 0.52], 0.22, 0.13, blue, X)),
  ...both((i) => drum("", [i * 0.55, -0.32, -0.52], 0.22, 0.13, blue, X)),
]);
export const block = prop("block", () => [box("", O, [1.34, 1.15, 1.2])]);
export const skater = prop("skater", () => [
  part("", { kind: "person", height: 1, width: 1, pose: "point" }),
  ...both((i) => box("", [i * 0.1, -0.8, 0.035], [0.058, 0.09, 0.38], blue)),
]);
export const scale = prop("scale", () => [
  drum("", [0, -0.24, 0], 0.061, 1.56),
  drum("", [0, -0.94, 0], 0.42, 0.12),
  box("", [0, 0.55, 0], [1.87, 0.095, 0.105]),
  drum("", [0, 0.6, 0], 0.01, 0.57, blue, undefined, 0.089),
  ball("", [0, 0.55, 0.065], 0.12),
  ...both((i) => drum("", [i * 0.86, -0.38, 0], 0.44, 0.15, blue, undefined, 0.24)),
  ...both((i) =>
    seq(3, (j) =>
      tube(
        "",
        [
          [i * 0.86, 0.55, 0],
          [i * 0.86 + 0.43 * Math.cos((j * 2 * pi) / 3), -0.31, 0.43 * Math.sin((j * 2 * pi) / 3)],
        ],
        0.018,
      ),
    ),
  ).flat(),
  ...both((i) => ring("", [i * 0.86, 0.52, 0], 0.075, 0.02)),
]);
export const lever = prop("lever", () => [
  drum("", [0, -0.3, 0], 0.04, 0.61, blue, undefined, 0.38),
  box("", O, [2.25, 0.12, 0.42], white, [0, 0, 0.18]),
]);
