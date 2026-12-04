// A Windows addition (not in the Mac app), 2026-11-27: a vector field F(x, y, z) of space, drawn by the app from its
// components. Rewritten from Dinis's Gemini sketch (campo-vetorial-3d.html) as a native figure in the app's style:
// arrows on a grid in a cube seen in perspective, longer where |F| is larger and dimmer at the back, a field line
// traced from a point, and div F and rot F at that point computed by the app. Only the mascot turns the view or moves
// the point; the student does not.

import { SafeFormula } from "../solid";
import { Anim, FigureCanvas, Params, slider } from "./figureCanvas";
import { Projection3D } from "./multivariable";
import { pretty } from "./series";

export type Vector3 = [number, number, number];

/** The fields offered by name; any other is given as P, Q, R in x, y, z. */
export const fieldPresets: Record<string, [string, string, string]> = {
  rotation: ["-y", "x", "0"],
  expansion: ["x", "y", "z"],
  saddle: ["x", "-y", "0"],
  product: ["y*z", "x*z", "x*y"],
};

export interface Field3D {
  texts: [string, string, string];
  value(x: number, y: number, z: number): Vector3;
}

export function field3D(params: Params): Field3D | null {
  const name = params.text("field")?.toLowerCase() ?? null;
  const preset = name ? fieldPresets[name] : undefined;
  if (name && !preset) return null;
  const texts = preset ?? [params.text("P") ?? "0", params.text("Q") ?? "0", params.text("R") ?? "0"];
  const formulas = texts.map((text) => SafeFormula.make(text, ["x", "y", "z"]));
  if (formulas.some((formula) => !formula)) return null;
  const [p, q, r] = formulas as [SafeFormula, SafeFormula, SafeFormula];
  return {
    texts: [pretty(p.text), pretty(q.text), pretty(r.text)],
    value: (x, y, z) => [p.value({ x, y, z }), q.value({ x, y, z }), r.value({ x, y, z })],
  };
}

/** div F and rot F at a point by central differences; null where F is undefined nearby. */
export function divergenceCurl(field: Field3D, x: number, y: number, z: number) {
  const h = 1e-4;
  const dx = (i: number) => (field.value(x + h, y, z)[i]! - field.value(x - h, y, z)[i]!) / (2 * h);
  const dy = (i: number) => (field.value(x, y + h, z)[i]! - field.value(x, y - h, z)[i]!) / (2 * h);
  const dz = (i: number) => (field.value(x, y, z + h)[i]! - field.value(x, y, z - h)[i]!) / (2 * h);
  const divergence = dx(0) + dy(1) + dz(2);
  const curl: Vector3 = [dy(2) - dz(1), dz(0) - dx(2), dx(1) - dy(0)];
  return [divergence, ...curl].every(Number.isFinite) ? { divergence, curl } : null;
}

/** A field line through `start`, both ways, in steps of fixed length (RK4 on the unit direction), kept in the cube. */
export function fieldLine(field: Field3D, start: Vector3, bound: number, step: number, steps = 70): Vector3[] {
  const direction = (p: Vector3): Vector3 | null => {
    const f = field.value(...p);
    const size = Math.hypot(...f);
    return f.every(Number.isFinite) && size > 1e-9 ? [f[0] / size, f[1] / size, f[2] / size] : null;
  };
  const add = (p: Vector3, v: Vector3, k: number): Vector3 => [p[0] + k * v[0], p[1] + k * v[1], p[2] + k * v[2]];
  const inside = (p: Vector3) => p.every((c) => Math.abs(c) <= bound);
  const walk = (sign: number) => {
    const path: Vector3[] = [];
    let p = start;
    for (let i = 0; i < steps; i++) {
      const k1 = direction(p);
      const k2 = k1 && direction(add(p, k1, (sign * step) / 2));
      const k3 = k2 && direction(add(p, k2, (sign * step) / 2));
      const k4 = k3 && direction(add(p, k3, sign * step));
      if (!k1 || !k2 || !k3 || !k4) break;
      const next: Vector3 = [0, 1, 2].map(
        (j) => p[j]! + ((sign * step) / 6) * (k1[j]! + 2 * k2[j]! + 2 * k3[j]! + k4[j]!),
      ) as Vector3;
      if (!inside(next)) break;
      path.push(next);
      p = next;
    }
    return path;
  };
  return [...walk(-1).reverse(), start, ...walk(1)];
}

/** Everything the figure shows; null for a field undefined at the point or zero everywhere it is drawn. */
export function field3DData(params: Params) {
  const field = field3D(params);
  if (!field) return null;
  const bound = params.number("bound") ?? 2;
  const density = Math.round(params.number("density") ?? 3);
  const scale = params.number("scale") ?? 1;
  const point: Vector3 = [params.number("x") ?? 1, params.number("y") ?? 0.5, params.number("z") ?? 0.5];
  const view = params.number("view") ?? 35;
  if (!(bound >= 0.5 && bound <= 5) || !(density >= 2 && density <= 4) || !(scale >= 0.25 && scale <= 2)) return null;
  if (!point.every((c) => Number.isFinite(c) && Math.abs(c) <= bound) || !(Math.abs(view) <= 180)) return null;
  const samples: { at: Vector3; f: Vector3 }[] = [];
  for (let i = 0; i < density; i++)
    for (let j = 0; j < density; j++)
      for (let k = 0; k < density; k++) {
        const at = [i, j, k].map((n) => -bound + (2 * bound * (n + 0.5)) / density) as Vector3;
        const f = field.value(...at);
        if (f.every(Number.isFinite)) samples.push({ at, f });
      }
  const strongest = Math.max(0, ...samples.map((s) => Math.hypot(...s.f)));
  if (!(strongest > 1e-9)) return null;
  const local = divergenceCurl(field, ...point);
  const atPoint = field.value(...point);
  if (!local || !atPoint.every(Number.isFinite)) return null;
  return { field, bound, density, scale, point, view, samples, strongest, ...local, atPoint };
}

export function vectorField3D(params: Params, title: string, language: string) {
  const d = field3DData(params);
  if (!d) return null;
  const { field, bound, density, scale, point, view, samples, strongest } = d;
  const canvas = new FigureCanvas(language);
  const projection = new Projection3D((view * Math.PI) / 180, 0.5);
  const k = 1.15 / bound;
  const at = (p: Vector3) => {
    const q = projection.project(...p);
    return { x: 5 + k * q.x, y: 2.95 + k * q.y };
  };
  // How far a point is from the viewer, 0 at the front and 1 at the back of the cube.
  const depth = (p: Vector3) => {
    const a = projection.azimuth;
    const away = p[0] * Math.sin(a) + p[1] * Math.cos(a);
    return (away / (bound * Math.SQRT2) + 1) / 2;
  };

  // The field first, so its line keeps its place at the top.
  canvas.caption(`F = (${canvas.list(field.texts)})`, { row: 0, color: "white" });

  // The cube and the axes.
  const corners = [-1, 1].flatMap((x) => [-1, 1].flatMap((y) => [-1, 1].map((z) => [x, y, z] as Vector3)));
  for (const c of corners)
    for (const e of corners) {
      const differs = [0, 1, 2].filter((i) => c[i] !== e[i]).length;
      if (differs !== 1 || c.join() > e.join()) continue;
      const p = at([c[0] * bound, c[1] * bound, c[2] * bound]),
        q = at([e[0] * bound, e[1] * bound, e[2] * bound]);
      canvas.line(p.x, p.y, q.x, q.y, { color: "muted", dashed: true });
    }
  for (const [axis, name] of [
    [0, "x"],
    [1, "y"],
    [2, "z"],
  ] as const) {
    const end: Vector3 = [0, 0, 0];
    end[axis] = bound * 1.15;
    const o = at([0, 0, 0]),
      e = at(end);
    canvas.arrow(o.x, o.y, e.x, e.y, { color: "muted" });
    canvas.label(name, e.x + 0.18, e.y + 0.12, { anchor: "leading", color: "white" });
  }

  // The arrows, back to front, each as long as |F| allows; the back ones dimmer.
  const reach = ((2 * bound) / density) * 0.8 * scale;
  const sorted = [...samples].sort((s, t) => depth(t.at) - depth(s.at));
  sorted.forEach((sample, index) => {
    const size = Math.hypot(...sample.f);
    if (!(size > 1e-9)) return;
    const length = Math.max(0.12 * reach, (reach * size) / strongest);
    const half: Vector3 = [0, 1, 2].map((i) => ((sample.f[i]! / size) * length) / 2) as Vector3;
    const p = at([sample.at[0] - half[0], sample.at[1] - half[1], sample.at[2] - half[2]]);
    const q = at([sample.at[0] + half[0], sample.at[1] + half[1], sample.at[2] + half[2]]);
    canvas.arrow(p.x, p.y, q.x, q.y, {
      color: depth(sample.at) > 0.55 ? "muted" : "white",
      visible: Anim.after(0.4 + (2.0 * index) / sorted.length),
    });
  });

  // The field line through the point, drawn from one end to the other, and the point itself.
  const lineAt = 2.8;
  const path = fieldLine(field, point, bound, bound / 25);
  const legs = path.length - 1;
  const drawing = 2.4;
  for (let i = 0; i < legs; i++) {
    const p = at(path[i]!),
      q = at(path[i + 1]!);
    canvas.line(p.x, p.y, q.x, q.y, { color: "accent", visible: Anim.after(lineAt + (drawing * i) / legs) });
  }
  const here = at(point);
  canvas.dot(here.x, here.y, { color: "accent", visible: Anim.after(lineAt) });
  const fHere = Math.hypot(...d.atPoint);
  if (fHere > 1e-9) {
    const tip = at([0, 1, 2].map((i) => point[i]! + (d.atPoint[i]! / fHere) * reach) as Vector3);
    canvas.arrow(here.x, here.y, tip.x, tip.y, { color: "accent", visible: Anim.after(lineAt) });
  }
  canvas.labelBeside(`P(${canvas.list(point.map((c) => canvas.number(c)))})`, here.x, here.y, {
    color: "accent",
    visible: Anim.after(lineAt),
  });

  const captionsAt = lineAt + drawing + 0.3;
  canvas.caption(
    `div F(P) = ${canvas.number(d.divergence)} · rot F(P) = (${canvas.list(d.curl.map((c) => canvas.number(c)))})`,
    { row: 1, color: "accent", visible: Anim.after(captionsAt) },
  );
  return canvas.illustration(title, Anim.duration(captionsAt + 1), [
    slider("x", "x", point[0], -bound, bound),
    slider("y", "y", point[1], -bound, bound),
    slider("z", "z", point[2], -bound, bound),
    slider("view", canvas.say("Vista (°)", "View (°)"), view, -180, 180),
    slider("scale", canvas.say("Escala", "Scale"), scale, 0.25, 2),
    slider("density", canvas.say("Densidade", "Density"), density, 2, 4),
  ]);
}

export const field3DFigures: Record<string, typeof vectorField3D> = { vectorField3D };
