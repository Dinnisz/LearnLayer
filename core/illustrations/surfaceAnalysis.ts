import type { SafeFormula } from "./solid";

/** Central differences; degenerate critical points are explicitly left undecided. */
export function surfaceDifferential(f: SafeFormula, x: number, y: number) {
  const h = 1e-3 * Math.max(1, Math.abs(x), Math.abs(y));
  const z = f.value({ x, y });
  const xp = f.value({ x: x + h, y }),
    xm = f.value({ x: x - h, y });
  const yp = f.value({ x, y: y + h }),
    ym = f.value({ x, y: y - h });
  const fx = (xp - xm) / (2 * h),
    fy = (yp - ym) / (2 * h);
  const xx = (xp - 2 * z + xm) / (h * h),
    yy = (yp - 2 * z + ym) / (h * h);
  const xy =
    (f.value({ x: x + h, y: y + h }) -
      f.value({ x: x + h, y: y - h }) -
      f.value({ x: x - h, y: y + h }) +
      f.value({ x: x - h, y: y - h })) /
    (4 * h * h);
  if (![z, fx, fy, xx, yy, xy].every(Number.isFinite)) return null;
  const determinant = xx * yy - xy * xy;
  const tolerance = 1e-5 * Math.max(1, Math.abs(xx * yy), xy * xy);
  const classification: "regular" | "saddle" | "minimum" | "maximum" | "inconclusive" =
    Math.hypot(fx, fy) > 1e-5
      ? "regular"
      : determinant < -tolerance
        ? "saddle"
        : determinant > tolerance
          ? xx > 0
            ? "minimum"
            : "maximum"
          : "inconclusive";
  return {
    x,
    y,
    z,
    fx,
    fy,
    xx,
    yy,
    xy,
    determinant,
    classification,
    tangent: (a: number, b: number) => z + fx * (a - x) + fy * (b - y),
  };
}
