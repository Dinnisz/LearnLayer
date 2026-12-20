import { prop, blue, dim, white, box, ball, drum, tube, seq, pi, arc, ring } from "../sceneKit";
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
  ),
]);
export const neck = prop("neck", () => [
  drum("", O, 0.12, 1.1, blue, Z),
  ...both((i) => drum("", [i * 0.58, 0, 0], 0.28, 0.32, white, [0, 0, (-i * pi) / 2], 0.12)),
]);
export const pump = prop("pump", () => [
  drum("", O, 0.7, 0.5, white, X),
  ring("", [0, 0, 0.26], 0.63, 0.045),
  ...seq(4, (i) => box("", [0, 0, 0.28], [0.98, 0.09, 0.04], blue, [0, 0, (i * pi) / 4])),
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
  box("handle", [0, 0.4, 0], [0.9, 0.13, 0.16], blue),
  drum("", [0, 0.21, 0], 0.08, 0.42),
]);
export const bucket = prop("bucket", (o) => [
  drum("", O, o.radius ?? 0.75, o.height ?? 1.5, dim, undefined, o.radius ?? 0.75, true),
  ring("rim", [0, (o.height ?? 1.5) / 2, 0], o.radius ?? 0.75, 0.034, white, X),
  drum("base", [0, -(o.height ?? 1.5) / 2, 0], o.radius ?? 0.75, 0.04),
  tube(
    "handle",
    arc(o.radius ?? 0.75, pi).map(([x, y]) => [x, y + 0.32, 0]),
  ),
]);
export const tank = prop("tank", () => [
  box("", O, [1.45, 1.65, 1.25], dim),
  box("water", [0, -0.22, 0], [1.38, 1.18, 1.18], "accentFaint"),
]);
export const liquid = prop("liquid", (o) => [drum("", O, o.radius ?? 0.75, o.level ?? 0.8, "accentFaint")]);
export const particles = prop("particles", () => [
  ...seq(8, (i) => ball("", [i * 0.23 - 0.8, Math.sin(i * 0.8) * 0.35, 0], 0.09, blue)),
]);
export const drops = prop("drops", () => [
  ...seq(3, (i) => ball("", [i * 0.2 - 0.2, i * 0.64 - 0.6, 0], 0.18 - i * 0.03, blue)),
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
