import type { Look, Point, ScenePart, ScenePrimitive, MetaphorScene } from "./types";
export const seq = <T>(count: number, fn: (i: number) => T) => Array.from({ length: count }, (_, i) => fn(i));
export const pi = Math.PI;
export const blue = "accent",
  dim = "faint",
  white = "structure";
export function cost(p: ScenePrimitive) {
  switch (p.kind) {
    case "box":
      return 12;
    case "torus":
      return 512;
    case "sphere":
      return 720;
    case "tube":
      return 768;
    case "arrow":
      return 32;
    case "surface":
      return 2 * (p.heights.length - 1) * (p.heights[0].length - 1);
    case "particles":
      return 20 * p.count;
    case "label":
      return 0;
    case "cylinder":
      return p.open ? 64 : 128;
    default:
      return 128;
  }
}
export function part(
  id: string,
  primitive: ScenePrimitive,
  position: Point = [0, 0, 0],
  look: Look = white,
  rotation?: Point,
): ScenePart {
  return { id, primitive, position, look, rotation, anchor: position, triangles: cost(primitive) };
}
export const box = (id: string, p: Point, size: Point, l?: Look, r?: Point) => part(id, { kind: "box", size }, p, l, r);
export const ball = (id: string, p: Point, radius: number, l?: Look) => part(id, { kind: "sphere", radius }, p, l);
export const drum = (
  id: string,
  p: Point,
  radiusTop: number,
  height: number,
  l?: Look,
  r?: Point,
  radiusBottom = radiusTop,
  open = false,
) => part(id, { kind: "cylinder", radiusTop, radiusBottom, height, open }, p, l, r);
export const ring = (id: string, p: Point, radius: number, tube = 0.04, l?: Look, r?: Point) =>
  part(id, { kind: "torus", radius, tube }, p, l, r);
export const tube = (id: string, path: Point[], radius = 0.03, l?: Look) =>
  part(id, { kind: "tube", path, radius }, [0, 0, 0], l);
export const arc = (radius = 1, end = 2 * pi): Point[] =>
  seq(49, (i) => [radius * Math.cos((end * i) / 48), radius * Math.sin((end * i) / 48), 0]);
export function scene(parts: ScenePart[], yaw = -0.48, pitch = 0.32): MetaphorScene {
  return { parts, camera: { yaw, pitch, fit: "all" }, bounds: { min: [-3.5, -2.5, -2.5], max: [3.5, 2.5, 2.5] } };
}
export type Options = {
  id?: string;
  at?: Point;
  scale?: number;
  look?: Look;
  radius?: number;
  height?: number;
  level?: number;
  path?: Point[];
  count?: number;
  coils?: number;
  heights?: number[][];
};
export function prop(name: string, create: (o: Options) => ScenePart[]) {
  return (opts: Options = {}) => {
    const { at = [0, 0, 0], id = name, scale: s = 1, look } = opts;
    const move = ([x, y, z]: Point): Point => [x * s + at[0], y * s + at[1], z * s + at[2]];
    return create(opts).map((child, i) => {
      const p = child.primitive;
      if (p.kind === "box") p.size = [p.size[0] * s, p.size[1] * s, p.size[2] * s];
      if ("radius" in p) p.radius *= s;
      if (p.kind === "torus") p.tube *= s;
      if (p.kind === "cylinder") {
        p.height *= s;
        p.radiusTop *= s;
        p.radiusBottom *= s;
      }
      if (p.kind === "tube") p.path = p.path.map(([x, y, z]) => [x * s, y * s, z * s]);
      if (p.kind === "surface") p.extent = p.extent.map((v) => v * s) as typeof p.extent;
      const anchor = p.kind === "tube" ? p.path[Math.floor(p.path.length / 2)] : null;
      const pos = move(child.position);
      return {
        ...child,
        id: i ? id + "." + (child.id || i) : id,
        look: look ?? child.look,
        position: pos,
        anchor: anchor ? ([pos[0] + anchor[0], pos[1] + anchor[1], pos[2] + anchor[2]] as Point) : pos,
      };
    });
  };
}
