// Local contour overlays; the model supplies only bounded JSON and safe expressions.
import { FigureCanvas, Params, PlottedField, PremadeFrame } from "./figureCanvas";
import { contourSegments, fieldRange, gradient } from "./multivariable";

export function differentialData(params: Params) {
  const f = PlottedField.make(params.text("f"));
  const x = params.number("x") ?? 1;
  const y = params.number("y") ?? 1;
  const angle = params.number("angle") ?? 0;
  if (!f || ![x, y, angle].every(Number.isFinite)) return null;
  const grad = gradient(f, x, y);
  const value = f.value(x, y);
  if (!grad || !Number.isFinite(value)) return null;
  const u = { x: Math.cos((angle * Math.PI) / 180), y: Math.sin((angle * Math.PI) / 180) };
  return { f, x, y, angle, grad, value, u, derivative: grad.x * u.x + grad.y * u.y };
}

export function differentialFigure(params: Params, title: string, language: string) {
  const data = differentialData(params);
  if (!data) return null;
  const { f, x, y, angle, grad, value, u, derivative } = data;
  const low = params.number("min") ?? -3;
  const high = params.number("max") ?? 3;
  if (!(low < high) || high - low > 100 || x < low || x > high || y < low || y > high) return null;
  const frame = PremadeFrame.equalScale(low, high, low, high);
  const canvas = new FigureCanvas(language);
  canvas.axes(frame);
  const range = fieldRange(f, frame);
  const contours = (field: PlottedField, level: number, color: string) => {
    for (const s of contourSegments(field, level, frame.xLow, frame.xHigh, frame.yLow, frame.yHigh, 64, 40))
      canvas.line(frame.x(s.x1), frame.y(s.y1), frame.x(s.x2), frame.y(s.y2), { color });
  };
  if (range) for (let i = 1; i <= 5; i++) contours(f, range.low + ((range.high - range.low) * i) / 6, "muted");
  contours(f, value, "accent");
  const arrow = (dx: number, dy: number, label: string, color: string, length = 0.8) => {
    const norm = Math.hypot(dx, dy);
    if (norm < 1e-8) return;
    // Display directions at a legible length; numerical magnitudes are printed below.
    const px = frame.x(x),
      py = frame.y(y);
    const vx = (dx / norm) * length,
      vy = (dy / norm) * length;
    // Shorten the whole vector at the plot edge, preserving its direction.
    const sx = vx > 0 ? (frame.right - px) / vx : vx < 0 ? (frame.left - px) / vx : Infinity;
    const sy = vy > 0 ? (frame.top - py) / vy : vy < 0 ? (frame.bottom - py) / vy : Infinity;
    const scale = Math.max(0, Math.min(1, sx, sy));
    if (scale < 1e-6) return;
    const ex = px + vx * scale,
      ey = py + vy * scale;
    canvas.arrow(px, py, ex, ey, { color });
    canvas.labelBeside(label, ex, ey, { color });
  };
  arrow(grad.x, grad.y, "∇f", "accent", 1.1);
  canvas.dot(frame.x(x), frame.y(y), { color: "white" });
  let caption: string;
  const gText = params.text("g");
  if (gText !== null) {
    const g = PlottedField.make(gText);
    const c = params.number("c") ?? 1;
    const gg = g && gradient(g, x, y);
    if (!g || !gg) return null;
    contours(g, c, "second");
    arrow(gg.x, gg.y, "∇g", "second", 0.65);
    const norm = gg.x ** 2 + gg.y ** 2;
    const lambda = norm > 1e-12 ? (grad.x * gg.x + grad.y * gg.y) / norm : null;
    const residual = lambda === null ? Infinity : Math.hypot(grad.x - lambda * gg.x, grad.y - lambda * gg.y);
    const on = Math.abs(g.value(x, y) - c) < 1e-4;
    caption =
      on && residual < 1e-4 && lambda !== null
        ? `∇f = λ∇g · λ = ${canvas.number(lambda)}`
        : canvas.say(
            "Move P até à restrição e alinha os gradientes",
            "Move P onto the constraint and align the gradients",
          );
  } else {
    arrow(u.x, u.y, "u", "second");
    caption = `Dᵤf = ∇f · u = ${canvas.number(derivative)}`;
  }
  canvas.caption(caption, { row: 0, color: "accent" });
  canvas.caption(
    `P = (${canvas.number(x)}; ${canvas.number(y)}) · ∇f = (${canvas.number(grad.x)}; ${canvas.number(grad.y)})`,
    { row: 1, color: "white" },
  );
  return canvas.illustration(title, 0, [
    { name: "x", label: "x₀", value: x, min: low, max: high },
    { name: "y", label: "y₀", value: y, min: low, max: high },
    ...(!gText ? [{ name: "angle", label: "θ (°)", value: angle, min: -180, max: 180 }] : []),
  ]);
}

export const differentialFigures: Record<string, typeof differentialFigure> = {
  gradientDirectional: differentialFigure,
  lagrange: differentialFigure,
};
