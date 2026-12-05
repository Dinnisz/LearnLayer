import { FigureCanvas, Params, PlottedField, PremadeFrame } from "./figureCanvas";
import { gradient, Projection3D, vectorSamples } from "./multivariable";

/** Independent boundary and area quadratures for Green on a disk. Undefined samples refuse the figure. */
export function greenIntegrals(p: PlottedField, q: PlottedField, r: number, orientation = 1) {
  if (!(r > 0 && r <= 4) || !Number.isFinite(p.value(0, 0)) || !Number.isFinite(q.value(0, 0))) return null;
  let boundary = 0,
    area = 0;
  const n = 256,
    m = 48,
    dt = (2 * Math.PI) / n,
    dr = r / m;
  for (let i = 0; i < n; i++) {
    const t = (i + 0.5) * dt,
      c = Math.cos(t),
      s = Math.sin(t);
    boundary += (p.value(r * c, r * s) * (-r * s) + q.value(r * c, r * s) * r * c) * dt;
    for (let j = 0; j < m; j++) {
      const rho = (j + 0.5) * dr,
        x = rho * c,
        y = rho * s;
      const gp = gradient(p, x, y),
        gq = gradient(q, x, y);
      if (!gp || !gq) return null;
      area += (gq.x - gp.y) * rho * dr * dt;
    }
  }
  return [boundary, area].every(Number.isFinite)
    ? { boundary: orientation * boundary, area: orientation * area }
    : null;
}

/** The polygon a Green figure is drawn on, counterclockwise: a rectangle from its bounds or a triangle from its
 * vertices; null for a circle (the default) or a degenerate shape. */
export function greenPolygon(params: Params): { x: number; y: number }[] | null {
  const region = params.text("region");
  let corners: { x: number; y: number }[];
  if (region === "rectangle") {
    const x0 = params.number("x0") ?? 0,
      x1 = params.number("x1") ?? 1,
      y0 = params.number("y0") ?? 0,
      y1 = params.number("y1") ?? 1;
    if (!(x1 > x0 && y1 > y0)) return null;
    corners = [
      { x: x0, y: y0 },
      { x: x1, y: y0 },
      { x: x1, y: y1 },
      { x: x0, y: y1 },
    ];
  } else if (region === "triangle") {
    const v = params.numbers("vertices");
    if (!v || v.length !== 6) return null;
    corners = [0, 2, 4].map((i) => ({ x: v[i]!, y: v[i + 1]! }));
  } else return null;
  if (!corners.every((c) => Number.isFinite(c.x) && Number.isFinite(c.y) && Math.abs(c.x) <= 6 && Math.abs(c.y) <= 6))
    return null;
  const signed = corners.reduce((sum, c, i) => {
    const d = corners[(i + 1) % corners.length]!;
    return sum + (c.x * d.y - d.x * c.y) / 2;
  }, 0);
  if (!(Math.abs(signed) > 1e-6)) return null;
  return signed > 0 ? corners : [...corners].reverse();
}

/** Independent boundary and area quadratures for Green on a convex polygon (counterclockwise). */
export function greenPolygonIntegrals(
  p: PlottedField,
  q: PlottedField,
  corners: { x: number; y: number }[],
  orientation = 1,
) {
  let boundary = 0,
    area = 0;
  const n = 400;
  for (let i = 0; i < corners.length; i++) {
    const a = corners[i]!,
      b = corners[(i + 1) % corners.length]!;
    for (let k = 0; k < n; k++) {
      const t = (k + 0.5) / n,
        x = a.x + t * (b.x - a.x),
        y = a.y + t * (b.y - a.y);
      boundary += (p.value(x, y) * (b.x - a.x) + q.value(x, y) * (b.y - a.y)) / n;
    }
  }
  // A fan of triangles from the first corner; each over (s, t) ∈ [0, 1]² by A + s(B − A) + s t (C − B).
  const m = 64;
  const first = corners[0]!;
  for (let i = 1; i + 1 < corners.length; i++) {
    const b = corners[i]!,
      c = corners[i + 1]!;
    const twice = Math.abs((b.x - first.x) * (c.y - first.y) - (c.x - first.x) * (b.y - first.y));
    for (let j = 0; j < m; j++)
      for (let k = 0; k < m; k++) {
        const s = (j + 0.5) / m,
          t = (k + 0.5) / m;
        const x = first.x + s * (b.x - first.x) + s * t * (c.x - b.x),
          y = first.y + s * (b.y - first.y) + s * t * (c.y - b.y);
        const gp = gradient(p, x, y),
          gq = gradient(q, x, y);
        if (!gp || !gq) return null;
        area += ((gq.x - gp.y) * s * twice) / (m * m);
      }
  }
  return [boundary, area].every(Number.isFinite)
    ? { boundary: orientation * boundary, area: orientation * area }
    : null;
}

/** ∮ and ∬ of a Green figure, on its circle or its polygon. */
export function greenResult(params: Params) {
  const p = PlottedField.make(params.text("P")),
    q = PlottedField.make(params.text("Q"));
  if (!p || !q) return null;
  const orientation = (params.number("orientation") ?? 1) < 0 ? -1 : 1;
  if (params.has("region")) {
    const corners = greenPolygon(params);
    return corners ? greenPolygonIntegrals(p, q, corners, orientation) : null;
  }
  return greenIntegrals(p, q, params.number("radius") ?? 1, orientation);
}

export function greenTheorem(params: Params, title: string, language: string) {
  const p = PlottedField.make(params.text("P")),
    q = PlottedField.make(params.text("Q"));
  const r = params.number("radius") ?? 1,
    orientation = (params.number("orientation") ?? 1) < 0 ? -1 : 1;
  if (!p || !q) return null;
  const corners = params.has("region") ? greenPolygon(params) : null;
  if (params.has("region") && !corners) return null;
  const result = greenResult(params);
  if (!result) return null;
  // A coarse numerical disagreement is not presented as a theorem verification.
  if (Math.abs(result.boundary - result.area) > 0.02 * Math.max(1, Math.abs(result.boundary))) return null;
  const canvas = new FigureCanvas(language);
  // A polygon is framed around itself and the origin; the circle keeps its fixed window.
  const xs = corners ? [0, ...corners.map((c) => c.x)] : [-4.5, 4.5],
    ys = corners ? [0, ...corners.map((c) => c.y)] : [-4.5, 4.5];
  const pad = corners ? 0.25 * Math.max(Math.max(...xs) - Math.min(...xs), Math.max(...ys) - Math.min(...ys)) : 0;
  const lowX = Math.min(...xs) - pad,
    highX = Math.max(...xs) + pad,
    lowY = Math.min(...ys) - pad,
    highY = Math.max(...ys) + pad;
  const frame = PremadeFrame.equalScale(lowX, highX, lowY, highY);
  canvas.axes(frame);
  const vectors = corners
    ? vectorSamples(p, q, lowX, highX, lowY, highY, 9, 7)
    : vectorSamples(p, q, -4, 4, -4, 4, 9, 7);
  const spacing = corners ? (highX - lowX) / 9 : 1;
  const max = Math.max(1e-9, ...vectors.map((v) => Math.hypot(v.dx, v.dy)));
  const scale = corners ? (0.6 * spacing) / max : 0.55 / Math.max(1, max);
  for (const v of vectors)
    canvas.arrow(frame.x(v.x), frame.y(v.y), frame.x(v.x + scale * v.dx), frame.y(v.y + scale * v.dy), {
      color: "muted",
    });
  if (corners) {
    for (let i = 0; i < corners.length; i++) {
      const a = corners[orientation > 0 ? i : (corners.length - i) % corners.length]!,
        b = corners[orientation > 0 ? (i + 1) % corners.length : (corners.length - i - 1) % corners.length]!;
      canvas.line(frame.x(a.x), frame.y(a.y), frame.x(b.x), frame.y(b.y), { color: "accent" });
      const mx = (a.x + b.x) / 2,
        my = (a.y + b.y) / 2,
        length = Math.hypot(b.x - a.x, b.y - a.y);
      const step = Math.min(0.35 * spacing, 0.2 * length) / length;
      canvas.arrow(frame.x(mx), frame.y(my), frame.x(mx + step * (b.x - a.x)), frame.y(my + step * (b.y - a.y)), {
        color: "second",
      });
    }
  } else {
    for (let i = 0; i < 96; i++) {
      const a = (i * 2 * Math.PI) / 96,
        b = ((i + 1) * 2 * Math.PI) / 96;
      canvas.line(
        frame.x(r * Math.cos(a)),
        frame.y(r * Math.sin(a)),
        frame.x(r * Math.cos(b)),
        frame.y(r * Math.sin(b)),
        { color: "accent" },
      );
    }
    for (const t of [0, Math.PI / 2, Math.PI, (3 * Math.PI) / 2])
      canvas.arrow(
        frame.x(r * Math.cos(t)),
        frame.y(r * Math.sin(t)),
        frame.x(r * Math.cos(t) - orientation * 0.35 * Math.sin(t)),
        frame.y(r * Math.sin(t) + orientation * 0.35 * Math.cos(t)),
        { color: "second" },
      );
  }
  const gp = gradient(p, 0, 0),
    gq = gradient(q, 0, 0);
  if (!gp || !gq) return null;
  canvas.caption(`∮ P dx + Q dy ≈ ${canvas.number(result.boundary)} · ∬ rot F dA ≈ ${canvas.number(result.area)}`, {
    row: 0,
    color: "accent",
  });
  canvas.caption(`rot F(0) = ${canvas.number(gq.x - gp.y)} · div F(0) = ${canvas.number(gp.x + gq.y)}`, {
    row: 1,
    color: "white",
  });
  const orientationSlider = {
    name: "orientation",
    label: canvas.say("Orientação (− / +)", "Orientation (− / +)"),
    value: orientation,
    min: -1,
    max: 1,
  };
  return canvas.illustration(
    title,
    0,
    corners ? [orientationSlider] : [{ name: "radius", label: "r", value: r, min: 0.25, max: 4 }, orientationSlider],
  );
}

/** Exact integrals for F=(-a y+b x, a x+b y, b z), a smooth field on all of R³. */
export function theorem3DData(params: Params) {
  const a = params.number("rotation") ?? 1,
    b = params.number("expansion") ?? 1,
    r = params.number("radius") ?? 1,
    tilt = params.number("tilt") ?? 0.5;
  const orientation = (params.number("orientation") ?? 1) < 0 ? -1 : 1;
  if (
    ![a, b, r, tilt].every(Number.isFinite) ||
    Math.abs(a) > 3 ||
    Math.abs(b) > 3 ||
    !(r >= 0.25 && r <= 3) ||
    Math.abs(tilt) > 1
  )
    return null;
  return {
    a,
    b,
    r,
    tilt,
    orientation,
    curl: 2 * a,
    divergence: 3 * b,
    circulation: orientation * 2 * a * Math.PI * r * r,
    flux: 4 * Math.PI * b * r ** 3,
  };
}
const defaultView = (-0.5 * 180) / Math.PI;
function spatialTheorem(gauss: boolean) {
  return (params: Params, title: string, language: string) => {
    const d = theorem3DData(params);
    if (!d) return null;
    const { a, b, r, tilt, orientation } = d;
    // The turn about z in degrees: the student drags it, the mascot may set it; −28,6° (−0,5 rad) is the figure's own.
    const view = params.number("view") ?? defaultView;
    if (!(Math.abs(view) <= 180)) return null;
    const canvas = new FigureCanvas(language),
      projection = new Projection3D((view * Math.PI) / 180, 0.5),
      // The surface fills the picture whatever its radius (the axes go a little past it).
      k = 1.6 / r;
    const point = (x: number, y: number, z: number) => {
      const p = projection.project(x, y, z);
      return { x: 5 + k * p.x, y: 2.45 + k * p.y };
    };
    const line = (p: number[], q: number[], color: string, arrow = false) => {
      const u = point(p[0]!, p[1]!, p[2]!),
        v = point(q[0]!, q[1]!, q[2]!);
      if (arrow) canvas.arrow(u.x, u.y, v.x, v.y, { color });
      else canvas.line(u.x, u.y, v.x, v.y, { color });
    };
    for (const [axis, name] of [
      [0, "x"],
      [1, "y"],
      [2, "z"],
    ] as const) {
      const end = [0, 0, 0];
      end[axis] = 1.5 * r;
      line([0, 0, 0], end, "muted", true);
      const p = point(...(end as [number, number, number]));
      canvas.labelBeside(name, p.x, p.y, { color: "white" });
    }
    const ring = (rho: number, z: number) => {
      for (let i = 0; i < 80; i++) {
        const t = (i * 2 * Math.PI) / 80,
          u = ((i + 1) * 2 * Math.PI) / 80;
        line(
          [rho * Math.cos(t), rho * Math.sin(t), gauss ? z : tilt * rho * Math.cos(t)],
          [rho * Math.cos(u), rho * Math.sin(u), gauss ? z : tilt * rho * Math.cos(u)],
          rho === r ? "accent" : "muted",
        );
      }
    };
    if (gauss)
      for (const phi of [-Math.PI / 3, -Math.PI / 6, 0, Math.PI / 6, Math.PI / 3])
        ring(r * Math.cos(phi), r * Math.sin(phi));
    else for (const fraction of [0.25, 0.5, 0.75, 1]) ring(r * fraction, 0);
    if (gauss) {
      for (let j = 0; j < 4; j++)
        for (let i = 0; i < 64; i++) {
          const t = (i * 2 * Math.PI) / 64,
            u = ((i + 1) * 2 * Math.PI) / 64,
            phi = (j * Math.PI) / 4;
          line(
            [r * Math.cos(t) * Math.cos(phi), r * Math.cos(t) * Math.sin(phi), r * Math.sin(t)],
            [r * Math.cos(u) * Math.cos(phi), r * Math.cos(u) * Math.sin(phi), r * Math.sin(u)],
            "muted",
          );
        }
    }
    // Field and positive normals on the integration surface.
    for (let i = 0; i < 8; i++) {
      const t = (i * Math.PI) / 4,
        x = r * Math.cos(t),
        y = r * Math.sin(t),
        z = gauss ? 0 : tilt * x;
      const f = [-a * y + b * x, a * x + b * y, b * z],
        norm = Math.max(1, Math.hypot(...f));
      line(
        [x, y, z],
        [x + (f[0]! / norm) * 0.7 * r, y + (f[1]! / norm) * 0.7 * r, z + (f[2]! / norm) * 0.7 * r],
        "accent",
        true,
      );
      if (!gauss)
        line(
          [x, y, z],
          [
            x - orientation * 0.3 * r * Math.sin(t),
            y + orientation * 0.3 * r * Math.cos(t),
            z - orientation * tilt * 0.3 * r * Math.sin(t),
          ],
          "second",
          true,
        );
      if (gauss && i % 2 === 0) line([x, y, z], [x * 1.18, y * 1.18, 0], "second", true);
    }
    if (!gauss) {
      // The normal the orientation follows, and the names of the surface and its boundary.
      const normal: [number, number, number] = [-tilt * orientation * r, 0, orientation * r];
      line([0, 0, 0], normal, "second", true);
      const tip = point(...normal);
      canvas.labelBeside("n", tip.x, tip.y, { color: "second" });
      const rim = point(r * Math.cos(-2.2), r * Math.sin(-2.2), tilt * r * Math.cos(-2.2));
      canvas.labelBeside("∂S", rim.x, rim.y, { color: "accent" });
    }
    canvas.caption(
      gauss
        ? `∯ F·n dS = ∭ div F dV = ${canvas.number(d.flux)}`
        : `∮ F·dr = ∬ rot F·n dS = ${canvas.number(d.circulation)}`,
      { row: 0, color: "accent" },
    );
    canvas.caption(`rot F = (0; 0; ${canvas.number(d.curl)}) · div F = ${canvas.number(d.divergence)}`, {
      row: 1,
      color: "white",
    });
    return canvas.illustration(title, 0, [
      { name: "radius", label: "r", value: r, min: 0.25, max: 3 },
      { name: "rotation", label: "a · F = (−ay+bx, ax+by, bz)", value: a, min: -3, max: 3 },
      { name: "expansion", label: "b", value: b, min: -3, max: 3 },
      ...(!gauss
        ? [
            { name: "tilt", label: "z = kx · k", value: tilt, min: -1, max: 1 },
            {
              name: "orientation",
              label: canvas.say("Normal (− / +)", "Normal (− / +)"),
              value: orientation,
              min: -1,
              max: 1,
            },
          ]
        : []),
      { name: "view", label: canvas.say("Vista (°)", "View (°)"), value: view, min: -180, max: 180 },
    ]);
  };
}
export const vectorTheoremFigures: Record<string, typeof greenTheorem> = {
  greenTheorem,
  stokesTheorem: spatialTheorem(false),
  gaussTheorem: spatialTheorem(true),
};
