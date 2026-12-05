// A Windows addition (not in the Mac app), 2026-11-27: a surface of space with a field on it, for Stokes, flux and
// Gauss beyond the disk and the sphere the theorem figures draw. The surface (paraboloid, hemisphere, sphere, cylinder,
// cone, box, a triangle of a plane) is drawn as a wire in the same projected canvas as the Stokes and Gauss figures,
// with its normals, its boundary and the field on it. The integrals are computed twice, independently: for Stokes the
// boundary's circulation and the curl's flux, for Gauss the flux out of the closed surface and the integral of div F
// over the solid. A figure whose two integrals disagree is not shown. Only the mascot turns the view.

import { Anim, FigureCanvas, Params, slider } from "./figureCanvas";
import { divergenceCurl, field3D, type Field3D, type Vector3 } from "./field3D";
import { Projection3D } from "./multivariable";

export const surfaceKinds = ["paraboloid", "hemisphere", "sphere", "cylinder", "cone", "box", "triangle"] as const;
export type SurfaceKind = (typeof surfaceKinds)[number];
export type FluxMode = "stokes" | "flux" | "gauss";

/** A piece of surface over [0, 1]²; `outward` tells which way its normal goes once oriented. */
interface Patch {
  at(u: number, v: number): Vector3;
  /** Straight lines in u and v (a face of a box, a triangle), drawn with one stroke each. */
  affine?: boolean;
}

export interface Surface {
  kind: SurfaceKind;
  /** The pieces whose normals are oriented (upward for an open surface, outward for a closed one). */
  patches: Patch[];
  /** The boundary of an open surface, counterclockwise seen from above; null for a closed one or a cylinder side. */
  boundary: ((t: number) => Vector3) | null;
  /** The solid inside a closed surface, over [0, 1]³; null for an open one. */
  solid: ((s: number, u: number, w: number) => Vector3) | null;
  /** A point inside, to orient the normals of an outward surface. */
  inside: Vector3;
  closed: boolean;
  /** Normals point away from `inside` (a closed surface, the side of a cylinder) rather than towards it. */
  outward: boolean;
  /** The surface as the student reads it, numbers written by `n`. */
  text(n: (value: number) => string): string;
}

const TAU = 2 * Math.PI;
const sub = (a: Vector3, b: Vector3): Vector3 => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
const dot = (a: Vector3, b: Vector3) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const cross = (a: Vector3, b: Vector3): Vector3 => [
  a[1] * b[2] - a[2] * b[1],
  a[2] * b[0] - a[0] * b[2],
  a[0] * b[1] - a[1] * b[0],
];
const num = (value: number) => String(Math.round(value * 100) / 100);

/** A disk of radius r at height z, the normal of either sign (oriented later). */
const diskPatch = (r: number, z: number, cx = 0, cy = 0): Patch => ({
  at: (u, v) => [cx + u * r * Math.cos(TAU * v), cy + u * r * Math.sin(TAU * v), z],
});

/** The surface the params describe; null when it is not one of these or its sizes make no sense. */
export function surfaceOf(params: Params): Surface | null {
  const kind = surfaceKinds.find((k) => k === params.text("surface")) ?? null;
  const wantsClosed = (params.number("closed") ?? 0) > 0;
  const circle =
    (r: number, z: number) =>
    (t: number): Vector3 => [r * Math.cos(TAU * t), r * Math.sin(TAU * t), z];
  const sized = (value: number) => value >= 0.2 && value <= 6;

  if (kind === "paraboloid") {
    // z = c + k ρ², cut by the plane z = bound.
    const c = params.number("c") ?? 4,
      k = params.number("k") ?? -1,
      bound = params.number("bound") ?? 0;
    const reach = Math.abs(k) > 1e-9 ? (bound - c) / k : NaN;
    if (!(reach > 0)) return null;
    const R = Math.sqrt(reach);
    if (!sized(R)) return null;
    const side: Patch = { at: (u, v) => [u * R * Math.cos(TAU * v), u * R * Math.sin(TAU * v), c + k * (u * R) ** 2] };
    return {
      kind,
      patches: wantsClosed ? [side, diskPatch(R, bound)] : [side],
      boundary: wantsClosed ? null : circle(R, bound),
      solid: wantsClosed
        ? (s, u, w) => {
            const rho = s * R,
              zs = c + k * rho * rho;
            const low = Math.min(zs, bound),
              high = Math.max(zs, bound);
            return [rho * Math.cos(TAU * u), rho * Math.sin(TAU * u), low + w * (high - low)];
          }
        : null,
      inside: wantsClosed ? [0, 0, (c + bound) / 2] : [0, 0, Math.max(c, bound) + 1],
      closed: wantsClosed,
      outward: wantsClosed,
      text: (n) => {
        const size = Math.abs(k) === 1 ? "" : n(Math.abs(k));
        const head = c === 0 ? `${k < 0 ? "−" : ""}${size}` : `${n(c)} ${k < 0 ? "−" : "+"} ${size}`;
        return `z = ${head}(x² + y²), z ${k < 0 ? "≥" : "≤"} ${n(bound)}`;
      },
    };
  }
  if (kind === "hemisphere" || kind === "sphere") {
    const r = params.number("r") ?? 1;
    if (!sized(r)) return null;
    const half = kind === "hemisphere";
    const phiMax = half ? Math.PI / 2 : Math.PI;
    const shell: Patch = {
      at: (u, v) => [
        r * Math.sin(u * phiMax) * Math.cos(TAU * v),
        r * Math.sin(u * phiMax) * Math.sin(TAU * v),
        r * Math.cos(u * phiMax),
      ],
    };
    const closed = !half || wantsClosed;
    return {
      kind,
      patches: half && closed ? [shell, diskPatch(r, 0)] : [shell],
      boundary: closed ? null : circle(r, 0),
      solid: closed
        ? (s, u, w) => [
            s * r * Math.sin(w * phiMax) * Math.cos(TAU * u),
            s * r * Math.sin(w * phiMax) * Math.sin(TAU * u),
            s * r * Math.cos(w * phiMax),
          ]
        : null,
      inside: closed ? [0, 0, half ? r / 3 : 0] : [0, 0, 2 * r],
      closed,
      outward: closed,
      text: (n) => `x² + y² + z² = ${n(r * r)}${half ? ", z ≥ 0" : ""}`,
    };
  }
  if (kind === "cylinder") {
    const r = params.number("r") ?? 1,
      z0 = params.number("z0") ?? 0,
      h = params.number("h") ?? 2;
    if (!sized(r) || !(h > 0 && h <= 8) || !(Math.abs(z0) <= 6)) return null;
    const side: Patch = { at: (u, v) => [r * Math.cos(TAU * v), r * Math.sin(TAU * v), z0 + u * h] };
    return {
      kind,
      patches: wantsClosed ? [side, diskPatch(r, z0), diskPatch(r, z0 + h)] : [side],
      boundary: null,
      solid: wantsClosed ? (s, u, w) => [s * r * Math.cos(TAU * u), s * r * Math.sin(TAU * u), z0 + w * h] : null,
      inside: [0, 0, z0 + h / 2],
      closed: wantsClosed,
      outward: true,
      text: (n) => `x² + y² = ${n(r * r)}, ${n(z0)} ≤ z ≤ ${n(z0 + h)}`,
    };
  }
  if (kind === "cone") {
    // z = k ρ up to z = h.
    const k = params.number("k") ?? 1,
      h = params.number("h") ?? 2;
    if (!(k > 0 && k <= 6) || !(h > 0 && h <= 8) || !sized(h / k)) return null;
    const R = h / k;
    const side: Patch = { at: (u, v) => [u * R * Math.cos(TAU * v), u * R * Math.sin(TAU * v), k * u * R] };
    return {
      kind,
      patches: wantsClosed ? [side, diskPatch(R, h)] : [side],
      boundary: wantsClosed ? null : circle(R, h),
      solid: wantsClosed
        ? (s, u, w) => {
            const rho = s * R;
            return [rho * Math.cos(TAU * u), rho * Math.sin(TAU * u), k * rho + w * (h - k * rho)];
          }
        : null,
      inside: wantsClosed ? [0, 0, (2 * h) / 3] : [0, 0, h + 1],
      closed: wantsClosed,
      outward: wantsClosed,
      text: (n) => `z = ${k === 1 ? "" : n(k)}√(x² + y²), 0 ≤ z ≤ ${n(h)}`,
    };
  }
  if (kind === "box") {
    const x0 = params.number("x0") ?? 0,
      x1 = params.number("x1") ?? 1,
      y0 = params.number("y0") ?? x0,
      y1 = params.number("y1") ?? x1,
      z0 = params.number("z0") ?? x0,
      z1 = params.number("z1") ?? x1;
    if (!(x1 > x0 && y1 > y0 && z1 > z0)) return null;
    if (Math.max(x1 - x0, y1 - y0, z1 - z0) > 8 || Math.max(...[x0, x1, y0, y1, z0, z1].map(Math.abs)) > 6) return null;
    const lerp = (a: number, b: number, t: number) => a + (b - a) * t;
    const face = (at: (u: number, v: number) => Vector3): Patch => ({ at, affine: true });
    return {
      kind,
      patches: [
        face((u, v) => [x0, lerp(y0, y1, u), lerp(z0, z1, v)]),
        face((u, v) => [x1, lerp(y0, y1, u), lerp(z0, z1, v)]),
        face((u, v) => [lerp(x0, x1, u), y0, lerp(z0, z1, v)]),
        face((u, v) => [lerp(x0, x1, u), y1, lerp(z0, z1, v)]),
        face((u, v) => [lerp(x0, x1, u), lerp(y0, y1, v), z0]),
        face((u, v) => [lerp(x0, x1, u), lerp(y0, y1, v), z1]),
      ],
      boundary: null,
      solid: (s, u, w) => [lerp(x0, x1, s), lerp(y0, y1, u), lerp(z0, z1, w)],
      inside: [(x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2],
      closed: true,
      outward: true,
      text: (n) => {
        // Where the decimal mark is a comma, the ends of an interval are split by "; ".
        const sep = n(0.5).includes(",") ? "; " : ", ";
        return `[${n(x0)}${sep}${n(x1)}] × [${n(y0)}${sep}${n(y1)}] × [${n(z0)}${sep}${n(z1)}]`;
      },
    };
  }
  if (kind === "triangle") {
    // The plane x/a + y/b + z/c = 1 in the first octant; closed, the tetrahedron under it.
    const a = params.number("a") ?? 1,
      b = params.number("b") ?? 1,
      c = params.number("c") ?? 1;
    if (![a, b, c].every((side) => side > 0 && side <= 6)) return null;
    const A: Vector3 = [a, 0, 0],
      B: Vector3 = [0, b, 0],
      C: Vector3 = [0, 0, c],
      O: Vector3 = [0, 0, 0];
    // (u, v) ↦ p + u (q − p) + u v (r − q): the triangle, its lines in v straight.
    const triangle = (p: Vector3, q: Vector3, r: Vector3): Patch => ({
      at: (u, v) => [0, 1, 2].map((i) => p[i]! + u * (q[i]! - p[i]!) + u * v * (r[i]! - q[i]!)) as Vector3,
      affine: true,
    });
    const corners = [A, B, C];
    const over = (value: number, name: string) => (value === 1 ? name : `${name}/${num(value)}`);
    return {
      kind,
      patches: wantsClosed
        ? [triangle(A, B, C), triangle(O, A, B), triangle(O, B, C), triangle(O, C, A)]
        : [triangle(A, B, C)],
      boundary: wantsClosed
        ? null
        : (t) => {
            const side = Math.min(2, Math.floor(t * 3)),
              s = t * 3 - side;
            const p = corners[side]!,
              q = corners[(side + 1) % 3]!;
            return [0, 1, 2].map((i) => p[i]! + s * (q[i]! - p[i]!)) as Vector3;
          },
      solid: wantsClosed ? (s, u, w) => [a * s, b * (1 - s) * u, c * (1 - s) * (1 - u) * w] : null,
      inside: wantsClosed ? [a / 4, b / 4, c / 4] : [a, b, c],
      closed: wantsClosed,
      outward: wantsClosed,
      text: () => `${over(a, "x")} + ${over(b, "y")} + ${over(c, "z")} = 1, x, y, z ≥ 0`,
    };
  }
  return null;
}

/** The partial derivatives of a patch at (u, v), and their cross product. */
function patchNormal(patch: Patch, u: number, v: number): Vector3 {
  const h = 1e-5;
  const pu = sub(patch.at(u + h, v), patch.at(u - h, v)).map((c) => c / (2 * h)) as Vector3;
  const pv = sub(patch.at(u, v + h), patch.at(u, v - h)).map((c) => c / (2 * h)) as Vector3;
  return cross(pu, pv);
}

/** The sign that orients a patch: away from `inside` for an outward surface, else up (n with z > 0). */
function orientation(surface: Surface, patch: Patch): number {
  // Several points, so a degenerate one (a pole, an apex) does not decide.
  let total = 0;
  for (const [u, v] of [
    [0.5, 0.3],
    [0.6, 0.7],
    [0.4, 0.55],
  ] as const) {
    const n = patchNormal(patch, u, v);
    total += surface.outward ? dot(n, sub(patch.at(u, v), surface.inside)) : n[2];
  }
  return Math.sign(total || 1);
}

/** ∬ G·n dS over the oriented surface, midpoint rule on each patch. */
export function surfaceIntegral(surface: Surface, g: (p: Vector3) => Vector3, n = 72): number {
  let total = 0;
  for (const patch of surface.patches) {
    const sign = orientation(surface, patch);
    for (let i = 0; i < n; i++)
      for (let j = 0; j < n; j++) {
        const u = (i + 0.5) / n,
          v = (j + 0.5) / n;
        total += sign * dot(g(patch.at(u, v)), patchNormal(patch, u, v));
      }
  }
  return total / (n * n);
}

/** ∮ F·dr along the boundary, counterclockwise seen from above. */
export function boundaryIntegral(surface: Surface, field: Field3D, n = 720): number | null {
  const curve = surface.boundary;
  if (!curve) return null;
  let total = 0;
  for (let i = 0; i < n; i++) {
    const p = curve(i / n),
      q = curve((i + 1) / n),
      mid = curve((i + 0.5) / n);
    total += dot(field.value(...mid), sub(q, p));
  }
  return total;
}

/** ∭ g dV over the solid (Gauss–Legendre is not needed: a fine midpoint rule with the map's Jacobian). */
export function volumeIntegral(surface: Surface, g: (p: Vector3) => number, n = 28): number | null {
  const map = surface.solid;
  if (!map) return null;
  const h = 1e-5;
  let total = 0;
  for (let i = 0; i < n; i++)
    for (let j = 0; j < n; j++)
      for (let k = 0; k < n; k++) {
        const s = (i + 0.5) / n,
          u = (j + 0.5) / n,
          w = (k + 0.5) / n;
        const ds = sub(map(s + h, u, w), map(s - h, u, w)).map((c) => c / (2 * h)) as Vector3;
        const du = sub(map(s, u + h, w), map(s, u - h, w)).map((c) => c / (2 * h)) as Vector3;
        const dw = sub(map(s, u, w + h), map(s, u, w - h)).map((c) => c / (2 * h)) as Vector3;
        total += g(map(s, u, w)) * Math.abs(dot(ds, cross(du, dw)));
      }
  return total / n ** 3;
}

/** What the figure shows, both ways when there are two; null when they disagree or a value is undefined. */
export function surfaceFluxData(params: Params) {
  const surface = surfaceOf(params);
  const field = field3D(params);
  if (!surface || !field) return null;
  // Stokes needs a boundary and Gauss a closed surface; a flux through a closed surface is checked as Gauss.
  const asked = params.text("mode") ?? (surface.closed ? "gauss" : surface.boundary ? "stokes" : "flux");
  if (asked !== "stokes" && asked !== "flux" && asked !== "gauss") return null;
  if ((asked === "stokes" && !surface.boundary) || (asked === "gauss" && !surface.closed)) return null;
  const mode: FluxMode = asked === "flux" && surface.closed ? "gauss" : asked;
  const curl = (p: Vector3): Vector3 => divergenceCurl(field, ...p)?.curl ?? [NaN, NaN, NaN];
  const divergence = (p: Vector3) => divergenceCurl(field, ...p)?.divergence ?? NaN;
  const agree = (a: number, b: number) => Math.abs(a - b) <= 0.01 * Math.max(1, Math.abs(a), Math.abs(b));
  if (mode === "stokes") {
    const line = boundaryIntegral(surface, field)!;
    const flux = surfaceIntegral(surface, curl);
    if (!Number.isFinite(line) || !Number.isFinite(flux) || !agree(line, flux)) return null;
    return { surface, field, mode, value: line, check: flux };
  }
  if (mode === "gauss") {
    const flux = surfaceIntegral(surface, (p) => field.value(...p));
    const volume = volumeIntegral(surface, divergence);
    if (volume === null || !Number.isFinite(flux) || !Number.isFinite(volume) || !agree(flux, volume)) return null;
    return { surface, field, mode, value: flux, check: volume };
  }
  const flux = surfaceIntegral(surface, (p) => field.value(...p));
  return Number.isFinite(flux) ? { surface, field, mode, value: flux, check: null } : null;
}

export function surfaceFlux(params: Params, title: string, language: string) {
  const d = surfaceFluxData(params);
  if (!d) return null;
  const { surface, field, mode } = d;
  const canvas = new FigureCanvas(language);
  const view = params.number("view") ?? -30;
  if (!(Math.abs(view) <= 180)) return null;
  const projection = new Projection3D((view * Math.PI) / 180, 0.5);

  // The wire of every patch, sampled once; it and the axes decide the window.
  const wires: Vector3[][] = [];
  for (const patch of surface.patches) {
    const legs = patch.affine ? 1 : 16;
    for (let i = 0; i <= 4; i++) wires.push(Array.from({ length: legs + 1 }, (_, j) => patch.at(i / 4, j / legs)));
    for (let j = 0; j <= (patch.affine ? 4 : 8); j++) {
      const across = patch.affine ? 4 : 8;
      wires.push(Array.from({ length: legs + 1 }, (_, i) => patch.at(i / legs, j / across)));
    }
  }
  const points = wires.flat();
  const extent = Math.max(...points.map((p) => Math.max(Math.abs(p[0]), Math.abs(p[1]), Math.abs(p[2]))), 0.5);
  const axisLength = 1.3 * extent;
  const axes: Vector3[] = [
    [axisLength, 0, 0],
    [0, axisLength, 0],
    [0, 0, axisLength],
  ];
  const flat = [...points, ...axes, [0, 0, 0] as Vector3].map((p) => projection.project(...p));
  const minX = Math.min(...flat.map((p) => p.x)),
    maxX = Math.max(...flat.map((p) => p.x));
  const minY = Math.min(...flat.map((p) => p.y)),
    maxY = Math.max(...flat.map((p) => p.y));
  const scale = Math.min(6.6 / Math.max(maxX - minX, 1e-6), 3.6 / Math.max(maxY - minY, 1e-6));
  const at = (p: Vector3) => {
    const q = projection.project(...p);
    return { x: 5 + scale * (q.x - (minX + maxX) / 2), y: 3.0 + scale * (q.y - (minY + maxY) / 2) };
  };
  const segment = (p: Vector3, q: Vector3, color: string, visible: string | null, arrow = false, dashed = false) => {
    const a = at(p),
      b = at(q);
    if (arrow) canvas.arrow(a.x, a.y, b.x, b.y, { color, visible });
    else canvas.line(a.x, a.y, b.x, b.y, { color, visible, dashed });
  };

  // The captions keep their rows before anything else is placed.
  const value = canvas.number(d.value);
  canvas.caption(
    mode === "stokes"
      ? `∮ F·dr = ∬ rot F·n dS = ${value}`
      : mode === "gauss"
        ? `∯ F·n dS = ∭ div F dV = ${value}`
        : `∬ F·n dS = ${value}`,
    { row: 0, color: "accent", visible: Anim.after(4.0) },
  );
  canvas.caption(`F = (${canvas.list(field.texts)}) · S: ${surface.text((v) => canvas.number(v))}`, {
    row: 1,
    color: "white",
  });

  for (const [index, end] of axes.entries()) {
    segment([0, 0, 0], end, "muted", null, true);
    const tip = at(end);
    canvas.label(["x", "y", "z"][index]!, tip.x + 0.15, tip.y + 0.12, { anchor: "leading", color: "white" });
  }
  wires.forEach((wire, index) => {
    const visible = Anim.after(0.3 + (1.2 * index) / wires.length);
    for (let i = 0; i + 1 < wire.length; i++) segment(wire[i]!, wire[i + 1]!, "muted", visible, false, true);
  });

  // The boundary with the way round it, for Stokes.
  if (surface.boundary) {
    const curve = surface.boundary;
    for (let i = 0; i < 96; i++) segment(curve(i / 96), curve((i + 1) / 96), "accent", Anim.after(1.7));
    for (const t of [0.1, 0.43, 0.76]) segment(curve(t), curve(t + 0.035), "accent", Anim.after(1.9), true);
    const label = at(curve(0.6));
    canvas.labelBeside("∂S", label.x, label.y, { color: "accent", visible: Anim.after(1.9) });
  }

  // Normals, oriented, a few on each patch.
  const unit = 0.32 * extent;
  let named = false;
  for (const patch of surface.patches) {
    const sign = orientation(surface, patch);
    for (const [u, v] of surface.patches.length > 1
      ? [[0.5, 0.35]]
      : [
          [0.45, 0.2],
          [0.6, 0.55],
          [0.35, 0.85],
        ]) {
      const n = patchNormal(patch, u!, v!);
      const size = Math.hypot(...n);
      if (!(size > 1e-9)) continue;
      const p = patch.at(u!, v!);
      const tip: Vector3 = [0, 1, 2].map((i) => p[i]! + (sign * unit * n[i]!) / size) as Vector3;
      segment(p, tip, "second", Anim.after(2.5), true);
      if (!named) {
        const t = at(tip);
        named = canvas.labelBeside("n", t.x, t.y, { color: "second", visible: Anim.after(2.5) });
      }
    }
  }

  // The field on the surface (for Stokes, the field itself; the caption names its curl).
  const samples: Vector3[] = [];
  for (const patch of surface.patches)
    for (const [u, v] of [
      [0.3, 0.1],
      [0.7, 0.35],
      [0.5, 0.6],
      [0.85, 0.85],
    ])
      samples.push(patch.at(u!, v!));
  const vectors = samples.map((p) => ({ p, f: field.value(...p) })).filter((s) => s.f.every(Number.isFinite));
  const strongest = Math.max(0, ...vectors.map((s) => Math.hypot(...s.f)));
  if (strongest > 1e-9)
    vectors.forEach((s, index) => {
      const size = Math.hypot(...s.f);
      if (!(size > 1e-9)) return;
      const length = (0.4 * extent * size) / strongest;
      const tip: Vector3 = [0, 1, 2].map((i) => s.p[i]! + (length * s.f[i]!) / size) as Vector3;
      segment(s.p, tip, "white", Anim.after(3.1 + (0.6 * index) / vectors.length), true);
    });

  return canvas.illustration(title, Anim.duration(4.8), [
    slider("view", canvas.say("Vista (°)", "View (°)"), view, -180, 180),
  ]);
}

export const surfaceFluxFigures: Record<string, typeof surfaceFlux> = { surfaceFlux };
