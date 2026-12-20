import { prop, part, blue, dim, white, box, ball, drum, tube, seq, pi, arc, ring } from "../sceneKit";
import type { Point } from "../types";
const O: Point = [0, 0, 0];
const X: Point = [pi / 2, 0, 0];
const Z: Point = [0, 0, -pi / 2];
const both = <T>(fn: (i: number) => T) => [fn(-1), fn(1)];
export const pipe = prop("pipe", (o) => [
  tube(
    "",
    o.path ?? [
      [-1, 0, 0],
      [0, 0, 0],
      [0.4, 0.4, 0],
      [0.4, 1, 0],
    ],
    o.radius ?? 0.22,
    dim,
  ),
  ...(!o.path
    ? [
        drum("", [-0.84, 0, 0], 0.285, 0.23, white, Z),
        drum("", [0.4, 0.85, 0], 0.285, 0.23),
        ring("", [0.4, 1, 0], 0.2, 0.047, white, X),
      ]
    : []),
]);
export const neck = prop("neck", () => [
  drum("", O, 0.12, 1.1, blue, Z),
  ...both((i) => drum("", [i * 0.58, 0, 0], 0.28, 0.32, white, [0, 0, (-i * pi) / 2], 0.12)),
]);
export const pump = prop("pump", () => [
  drum("", O, 0.71, 0.52, white, X),
  ring("flange", [0, 0, 0.29], 0.68, 0.083),
  ...seq(4, (i) => box("", [0, 0, 0.325], [1, 0.126, 0.092], blue, [0, 0, (i * pi) / 4])),
  drum("hub", [0, 0, 0.375], 0.18, 0.15, white, X),
  ...seq(6, (i) =>
    drum("", [0.68 * Math.cos((i * pi) / 3), 0.68 * Math.sin((i * pi) / 3), 0.37], 0.044, 0.067, white, X),
  ),
  ring("", [0, 0, -0.25], 0.69, 0.06),
]);
export const tap = prop("tap", (o) => [
  tube(
    "",
    o.path ?? [
      [-0.8, 0, 0],
      [0.38, 0, 0],
      [0.6, -0.18, 0],
      [0.6, -0.58, 0],
    ],
    0.16,
  ),
  drum("spout", [0.6, -0.56, 0], 0.2, 0.12),
  box("handle", [0, 0.4, 0], [0.9, 0.13, 0.16], blue),
  drum("", [0, 0.21, 0], 0.08, 0.42),
]);
export const bucket = prop("bucket", (o) => [
  drum("", O, o.radius ?? 0.75, o.height ?? 1.5, dim, undefined, o.radius ?? 0.75, true),
  ring("rim", [0, (o.height ?? 1.5) / 2, 0], o.radius ?? 0.75, 0.058, white, X),
  drum("base", [0, -(o.height ?? 1.5) / 2, 0], o.radius ?? 0.75, 0.06),
  tube(
    "handle",
    arc(o.radius ?? 0.75, pi).map(([x, y]) => [x, y * 0.68 + (o.height ?? 1.5) * 0.32, -0.57 * y]),
    0.055,
  ),
  ...both((i) => ball("", [i * (o.radius ?? 0.75), (o.height ?? 1.5) * 0.32, 0], 0.09)),
]);
export const tank = prop("tank", () => [
  box("", O, [1.45, 1.65, 1.25], dim),
  box("water", [0, -0.22, 0], [1.38, 1.18, 1.18], "accentFaint"),
  ...both((i) => box("", [i * 0.72, 0.83, 0], [0.1, 0.105, 1.31])),
  ...both((i) => box("", [0, 0.83, i * 0.63], [1.46, 0.105, 0.1])),
]);
export const liquid = prop("liquid", (o) => [drum("", O, o.radius ?? 0.75, o.level ?? 0.8, "accentFaint")]);
export const particles = prop("particles", (o) => [
  ...(o.reduced
    ? [part("", { kind: "arrow", from: [-0.85, 0, 0], to: [0.85, 0, 0] }, O, blue)]
    : seq(8, (i) => ball("", [i * 0.23 - 0.8, Math.sin(i * 0.8) * 0.35, 0], 0.09, blue))),
]);
export const drops = prop("drops", () => [
  ...seq(3, (i) =>
    part(
      "",
      {
        kind: "profile",
        points: [
          [0, -0.32],
          [0.125, -0.29],
          [0.215, -0.2],
          [0.24, -0.08],
          [0.215, 0.02],
          [0.13, 0.16],
          [0.045, 0.34],
          [0, 0.49],
        ],
      },
      [(i - 1) * 0.52, i === 1 ? 0.37 : -0.26, 0],
      i === 1 ? blue : white,
    ),
  ),
]);
export const manometer = prop("manometer", () => [
  tube(
    "",
    [
      [-0.55, 0.8, 0],
      [-0.55, -0.4, 0],
      [0, -0.8, 0],
      [0.55, -0.4, 0],
      [0.55, 0.8, 0],
    ],
    0.18,
    dim,
  ),
  tube(
    "",
    [
      [-0.55, 0.35, 0],
      [-0.55, -0.4, 0],
      [0, -0.8, 0],
      [0.55, -0.4, 0],
      [0.55, -0.2, 0],
    ],
    0.13,
    blue,
  ),
]);
