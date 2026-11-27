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

export function greenTheorem(params: Params, title: string, language: string) {
  const p = PlottedField.make(params.text("P")),
    q = PlottedField.make(params.text("Q"));
  const r = params.number("radius") ?? 1,
    orientation = (params.number("orientation") ?? 1) < 0 ? -1 : 1;
  if (!p || !q) return null;
  const result = greenIntegrals(p, q, r, orientation);
  if (!result) return null;
  // A coarse numerical disagreement is not presented as a theorem verification.
  if (Math.abs(result.boundary - result.area) > 0.02 * Math.max(1, Math.abs(result.boundary))) return null;
  const canvas = new FigureCanvas(language),
    frame = PremadeFrame.equalScale(-4.5, 4.5, -4.5, 4.5);
  canvas.axes(frame);
  const vectors = vectorSamples(p, q, -4, 4, -4, 4, 9, 7);
  const max = Math.max(1, ...vectors.map((v) => Math.hypot(v.dx, v.dy)));
  for (const v of vectors)
    canvas.arrow(frame.x(v.x), frame.y(v.y), frame.x(v.x + (0.55 * v.dx) / max), frame.y(v.y + (0.55 * v.dy) / max), {
      color: "muted",
    });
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
  return canvas.illustration(title, 0, [
    { name: "radius", label: "r", value: r, min: 0.25, max: 4 },
    {
      name: "orientation",
      label: canvas.say("Orientação (− / +)", "Orientation (− / +)"),
      value: orientation,
      min: -1,
      max: 1,
    },
  ]);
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
function spatialTheorem(gauss: boolean) {
  return (params: Params, title: string, language: string) => {
    const d = theorem3DData(params);
    if (!d) return null;
    const { a, b, r, tilt, orientation } = d;
    const canvas = new FigureCanvas(language),
      projection = new Projection3D(-0.5, 0.5),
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
    ]);
  };
}
export const vectorTheoremFigures: Record<string, typeof greenTheorem> = {
  greenTheorem,
  stokesTheorem: spatialTheorem(false),
  gaussTheorem: spatialTheorem(true),
};
