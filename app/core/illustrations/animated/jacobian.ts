// A Windows addition (not in the Mac app), 2026-11-27: the Jacobian of a change of variables, drawn by the app from
// the map's formulas. Rewritten from Dinis's Gemini sketch (jacobiano.html) as a native figure in the app's style:
// the (u, v) plane with a grid and a small rectangle beside the (x, y) plane with the grid carried by the map, the
// image of the rectangle, the tangent vectors ∂r/∂u Δu and ∂r/∂v Δv and the area |J| Δu Δv. Only the mascot moves its
// values (the point, the rectangle, the ellipse's a and b); the student does not.

import { SafeFormula } from "../solid";
import { Anim, FigureCanvas, Params, PremadeFrame, slider } from "./figureCanvas";
import type { Point } from "./multivariable";
import { pretty } from "./series";

/** The maps offered by name; any other is given as x(u, v) and y(u, v). */
export const jacobianPresets = ["polar", "linear", "ellipse"] as const;
export type JacobianPreset = (typeof jacobianPresets)[number];

/** A change of variables (u, v) ↦ (x, y), checked to be maths in u and v only. */
export interface ChangeOfVariables {
  preset: JacobianPreset | null;
  /** The names of the two old variables as the student writes them (r, θ for polar coordinates). */
  names: [string, string];
  /** The formulas as printed. */
  xText: string;
  yText: string;
  map(u: number, v: number): Point;
  /** The Jacobian written as the student would simplify it, when the map is a named one. */
  exact: ((u: number, v: number) => number) | null;
  exactText: string | null;
}

export function changeOfVariables(params: Params): ChangeOfVariables | null {
  const name = params.text("map")?.toLowerCase() ?? null;
  const preset = jacobianPresets.find((preset) => preset === name) ?? null;
  const a = params.number("a") ?? 2;
  const b = params.number("b") ?? 1;
  if (preset === "polar")
    return {
      preset,
      names: ["r", "θ"],
      xText: "r cos θ",
      yText: "r sin θ",
      map: (r, t) => ({ x: r * Math.cos(t), y: r * Math.sin(t) }),
      exact: (r) => r,
      exactText: "r",
    };
  if (preset === "linear")
    return {
      preset,
      names: ["u", "v"],
      xText: "u + v",
      yText: "u − v",
      map: (u, v) => ({ x: u + v, y: u - v }),
      exact: () => -2,
      exactText: "−2",
    };
  if (preset === "ellipse") {
    if (!(a > 0 && a <= 4 && b > 0 && b <= 4)) return null;
    return {
      preset,
      names: ["u", "v"],
      xText: scaled(a, "u"),
      yText: scaled(b, "v"),
      map: (u, v) => ({ x: a * u, y: b * v }),
      exact: () => a * b,
      exactText: "ab",
    };
  }
  if (name !== null) return null;
  const fx = SafeFormula.make(params.text("x"), ["u", "v"]);
  const fy = SafeFormula.make(params.text("y"), ["u", "v"]);
  if (!fx || !fy) return null;
  return {
    preset: null,
    names: ["u", "v"],
    xText: pretty(fx.text),
    yText: pretty(fy.text),
    map: (u, v) => ({ x: fx.value({ u, v }), y: fy.value({ u, v }) }),
    exact: null,
    exactText: null,
  };
}

/** The columns ∂r/∂u and ∂r/∂v of the Jacobian matrix by central differences, and its determinant. */
export function jacobianAt(map: ChangeOfVariables["map"], u: number, v: number) {
  const h = 1e-5;
  const pu = map(u + h, v),
    mu = map(u - h, v),
    pv = map(u, v + h),
    mv = map(u, v - h);
  const ru = { x: (pu.x - mu.x) / (2 * h), y: (pu.y - mu.y) / (2 * h) };
  const rv = { x: (pv.x - mv.x) / (2 * h), y: (pv.y - mv.y) / (2 * h) };
  const determinant = ru.x * rv.y - ru.y * rv.x;
  return [ru.x, ru.y, rv.x, rv.y, determinant].every(Number.isFinite) ? { ru, rv, determinant } : null;
}

/** The image of the rectangle's boundary, walked once round, `samples` points a side. */
export function imageBoundary(
  map: ChangeOfVariables["map"],
  u0: number,
  v0: number,
  du: number,
  dv: number,
  samples = 24,
): Point[] {
  const corners: [number, number][] = [
    [u0, v0],
    [u0 + du, v0],
    [u0 + du, v0 + dv],
    [u0, v0 + dv],
  ];
  const points: Point[] = [];
  for (let side = 0; side < 4; side++) {
    const [ua, va] = corners[side]!;
    const [ub, vb] = corners[(side + 1) % 4]!;
    for (let i = 0; i < samples; i++) {
      const s = i / samples;
      points.push(map(ua + (ub - ua) * s, va + (vb - va) * s));
    }
  }
  return points;
}

/** Area of a closed polygon (shoelace), always positive. */
export function polygonArea(points: Point[]): number {
  let twice = 0;
  for (let i = 0; i < points.length; i++) {
    const p = points[i]!,
      q = points[(i + 1) % points.length]!;
    twice += p.x * q.y - q.x * p.y;
  }
  return Math.abs(twice) / 2;
}

/** Everything the figure shows, computed once; null when the map is undefined or degenerate where it is drawn. */
export function jacobianData(params: Params) {
  const change = changeOfVariables(params);
  if (!change) return null;
  const polar = change.preset === "polar";
  const u0 = params.number("u0") ?? (polar ? 1.5 : 1);
  const v0 = params.number("v0") ?? (polar ? 0.6 : 0.5);
  const du = params.number("du") ?? (polar ? 0.5 : 0.5);
  const dv = params.number("dv") ?? (polar ? 0.4 : 0.5);
  if (![u0, v0, du, dv].every(Number.isFinite) || !(du > 0 && du <= 2 && dv > 0 && dv <= 2)) return null;
  if (Math.abs(u0) > 6 || Math.abs(v0) > 7 || (polar && u0 < 0)) return null;
  const center = jacobianAt(change.map, u0 + du / 2, v0 + dv / 2);
  const corner = jacobianAt(change.map, u0, v0);
  if (!center || !corner) return null;
  const boundary = imageBoundary(change.map, u0, v0, du, dv);
  if (!boundary.every((p) => Number.isFinite(p.x) && Number.isFinite(p.y))) return null;
  const imageArea = polygonArea(boundary);
  const estimate = Math.abs(center.determinant) * du * dv;
  // The named maps' Jacobian is known: a numerical one that disagrees is not shown.
  if (change.exact) {
    const exact = change.exact(u0 + du / 2, v0 + dv / 2);
    if (Math.abs(exact - center.determinant) > 1e-4 * Math.max(1, Math.abs(exact))) return null;
  }
  // A map that folds or collapses the rectangle is not a change of variables there.
  if (!(imageArea > 1e-6)) return null;
  // The grid round the rectangle, in the old variables.
  const uLow = polar ? 0 : Math.min(-1, u0 - 1),
    uHigh = polar ? Math.max(2, u0 + du + 0.5) : Math.max(1, u0 + du + 1);
  const vLow = polar ? Math.min(0, v0 - 0.3) : Math.min(-1, v0 - 1),
    vHigh = polar ? Math.max(Math.PI / 2, v0 + dv + 0.3) : Math.max(1, v0 + dv + 1);
  return { change, u0, v0, du, dv, center, corner, boundary, imageArea, estimate, uLow, uHigh, vLow, vHigh };
}

/** `k u`, or just `u` when k is 1. */
function scaled(k: number, name: string): string {
  if (k === 1) return name;
  return `${Number.isInteger(k) ? String(k) : String(Math.round(k * 100) / 100)} ${name}`;
}

/** Evenly spaced values over [low, high], `count` of them, ends included. */
function spread(low: number, high: number, count: number): number[] {
  return Array.from({ length: count }, (_, i) => low + ((high - low) * i) / (count - 1));
}

export function jacobianMap(params: Params, title: string, language: string) {
  const d = jacobianData(params);
  if (!d) return null;
  const { change, u0, v0, du, dv, center, corner, boundary, uLow, uHigh, vLow, vHigh } = d;
  const [uName, vName] = change.names;
  const canvas = new FigureCanvas(language);
  const left = PremadeFrame.equalScale(uLow, uHigh, vLow, vHigh, 0.45, 4.35, 1.4, 4.6);
  // The image grid decides the right-hand window.
  const lines: { points: Point[]; along: "u" | "v" }[] = [];
  for (const u of spread(uLow, uHigh, 6))
    lines.push({ along: "v", points: spread(vLow, vHigh, 40).map((v) => change.map(u, v)) });
  for (const v of spread(vLow, vHigh, 6))
    lines.push({ along: "u", points: spread(uLow, uHigh, 40).map((u) => change.map(u, v)) });
  const xs = lines.flatMap((line) => line.points.map((p) => p.x)).concat(boundary.map((p) => p.x));
  const ys = lines.flatMap((line) => line.points.map((p) => p.y)).concat(boundary.map((p) => p.y));
  if (![...xs, ...ys].every(Number.isFinite)) return null;
  const right = PremadeFrame.equalScale(
    Math.min(...xs),
    Math.max(...xs),
    Math.min(...ys),
    Math.max(...ys),
    5.65,
    9.55,
    1.4,
    4.6,
  );

  // The old plane: its axes and grid, then the small rectangle.
  const panelAxes = (frame: PremadeFrame, xName: string, yName: string) => {
    canvas.arrow(frame.left, frame.axisY, frame.right + 0.15, frame.axisY, { color: "muted" });
    canvas.arrow(frame.axisX, frame.bottom, frame.axisX, frame.top + 0.15, { color: "muted" });
    canvas.label(xName, frame.right + 0.2, frame.axisY + 0.25, { anchor: "trailing", color: "white" });
    canvas.label(yName, frame.axisX + 0.15, frame.top + 0.1, { anchor: "leading", color: "white" });
  };
  panelAxes(left, uName, vName);
  for (const u of spread(uLow, uHigh, 6))
    canvas.line(left.x(u), left.y(vLow), left.x(u), left.y(vHigh), { color: "muted", dashed: true });
  for (const v of spread(vLow, vHigh, 6))
    canvas.line(left.x(uLow), left.y(v), left.x(uHigh), left.y(v), { color: "muted", dashed: true });
  const rectangle: [number, number][] = [
    [u0, v0],
    [u0 + du, v0],
    [u0 + du, v0 + dv],
    [u0, v0 + dv],
  ];
  for (let i = 0; i < 4; i++) {
    const [ua, va] = rectangle[i]!,
      [ub, vb] = rectangle[(i + 1) % 4]!;
    canvas.line(left.x(ua), left.y(va), left.x(ub), left.y(vb), { color: "accent", visible: Anim.after(0.9) });
  }
  canvas.dot(left.x(u0), left.y(v0), { color: "accent", visible: Anim.after(0.9) });

  // The map carries the grid across, line by line.
  const between = 2.2;
  canvas.arrow(4.75, 3.2, 5.35, 3.2, { color: "white", visible: Anim.after(1.6) });
  canvas.label("T", 5.05, 3.55, { color: "white", visible: Anim.after(1.6) });
  panelAxes(right, "x", "y");
  lines.forEach((line, index) => {
    const visible = Anim.after(between + 0.12 * index);
    for (let i = 0; i + 1 < line.points.length; i++) {
      const p = line.points[i]!,
        q = line.points[i + 1]!;
      canvas.line(right.x(p.x), right.y(p.y), right.x(q.x), right.y(q.y), { color: "muted", dashed: true, visible });
    }
  });
  const imageAt = between + 0.12 * lines.length + 0.3;
  for (let i = 0; i < boundary.length; i++) {
    const p = boundary[i]!,
      q = boundary[(i + 1) % boundary.length]!;
    canvas.line(right.x(p.x), right.y(p.y), right.x(q.x), right.y(q.y), {
      color: "accent",
      visible: Anim.after(imageAt),
    });
  }

  // The tangent vectors at the corner span the parallelogram whose area is |J| Δu Δv.
  const p0 = change.map(u0, v0);
  const a = { x: corner.ru.x * du, y: corner.ru.y * du };
  const b = { x: corner.rv.x * dv, y: corner.rv.y * dv };
  const vectorsAt = imageAt + 0.8;
  const at = (x: number, y: number) => ({ x: right.x(x), y: right.y(y) });
  const o = at(p0.x, p0.y),
    oa = at(p0.x + a.x, p0.y + a.y),
    ob = at(p0.x + b.x, p0.y + b.y),
    oab = at(p0.x + a.x + b.x, p0.y + a.y + b.y);
  canvas.dot(o.x, o.y, { color: "accent", visible: Anim.after(imageAt) });
  canvas.arrow(o.x, o.y, oa.x, oa.y, { color: "second", visible: Anim.after(vectorsAt) });
  canvas.arrow(o.x, o.y, ob.x, ob.y, { color: "second", visible: Anim.after(vectorsAt + 0.4) });
  canvas.line(oa.x, oa.y, oab.x, oab.y, { color: "second", dashed: true, visible: Anim.after(vectorsAt + 0.8) });
  canvas.line(ob.x, ob.y, oab.x, oab.y, { color: "second", dashed: true, visible: Anim.after(vectorsAt + 0.8) });
  const captionsAt = vectorsAt + 1.3;
  canvas.labelBeside(`∂/∂${uName}`, oa.x, oa.y, { color: "second", visible: Anim.after(vectorsAt) });
  canvas.labelBeside(`∂/∂${vName}`, ob.x, ob.y, { color: "second", visible: Anim.after(vectorsAt + 0.4) });
  canvas.label(`x = ${change.xText} · y = ${change.yText}`, 7.6, 0.98, {
    color: "white",
    visible: Anim.after(between),
  });

  const formula = change.exactText ? `J = ${change.exactText} = ` : "J ≈ ";
  canvas.caption(
    `${formula}${canvas.number(center.determinant)} · ${canvas.say("área", "area")} ≈ |J|·Δ${uName}·Δ${vName} = ${canvas.number(d.estimate)}`,
    { row: 0, color: "accent", visible: Anim.after(captionsAt) },
  );
  canvas.caption(`∬ f(x, y) dx dy = ∬ f·|J| d${uName} d${vName}`, {
    row: 1,
    color: "white",
    visible: Anim.after(captionsAt + 0.6),
  });
  const parameters = [
    slider("u0", `${uName}₀`, u0, change.preset === "polar" ? 0.2 : -3, 3),
    slider("v0", `${vName}₀`, v0, change.preset === "polar" ? 0 : -3, change.preset === "polar" ? 3 : 3),
    slider("du", `Δ${uName}`, du, 0.1, 1.5),
    slider("dv", `Δ${vName}`, dv, 0.1, 1.5),
    ...(change.preset === "ellipse"
      ? [slider("a", "a", params.number("a") ?? 2, 0.5, 3), slider("b", "b", params.number("b") ?? 1, 0.5, 3)]
      : []),
  ];
  return canvas.illustration(title, Anim.duration(captionsAt + 1), parameters);
}

export const jacobianFigures: Record<string, typeof jacobianMap> = { jacobianMap };
