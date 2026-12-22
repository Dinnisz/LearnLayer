import type { MetaphorSpec } from "./types";
import type { Values } from "./spec";
import { law } from "./evidence";
import { plain } from "./binding";
/** A printed result agrees when it is within 1 %, or is the value rounded to the digits it is written with. */
export function agrees(printed: string, value: number): boolean {
  const [digits = "", power = "0"] = printed.toLowerCase().split("e");
  const decimals = digits.split(".")[1]?.length ?? 0;
  // Only digits after the point are taken as rounding: a bare «2» is not «2.4 rounded».
  const rounding = decimals > 0 ? 0.5 * 10 ** (Number(power) - decimals) : 0;
  return Math.abs(Number(printed) - value) <= Math.max(1e-9, 0.01 * Math.abs(value), rounding * (1 + 1e-9));
}
/** The number a line ends on after «name =»: «T = 2π√(0.5/200) = 0.31 s» says 0.31, and «T = 2π√(m/k)» says none. */
function results(text: string, name: string): string[] {
  const found = text.matchAll(new RegExp("(?:^|[^\\p{L}\\d])" + name + "\\s*[=≈]([^\\n;]*)", "gu"));
  return Array.from(found).flatMap((m) => {
    for (const side of m[1]!.split(/[=≈]/)) {
      const n = /^\s*([-+]?\d+(?:\.\d+)?(?:e[+-]?\d+)?)(?![\d.])(?!\s*[π√×*/^(+·⋅∙-])/iu.exec(side);
      if (n) return [n[1]!];
    }
    return [];
  });
}
export function invariantFailure(s: MetaphorSpec, v: Values, variant: string, work: string) {
  // Line by line, so a formula is never read together with the next line's result.
  const lines = work.split("\n").map(plain).join("\n");
  if (s.tier === "Q" && !["water-circuit", "bucket-rate"].includes(s.id)) {
    const outputs = s.derive(v, variant);
    const derived = Object.entries(s.params).filter(([, p]) => p.role === "derived");
    if (
      derived.some(([k, p]) => {
        const n = outputs[k];
        return n == null || !Number.isFinite(n) || n < p.domain[0] || n > p.domain[1];
      })
    )
      return "Incomplete or undefined relation";
    // These models have fixed geometry. A correct number cannot justify showing
    // a different experiment (for example a board with the wrong row count).
    if (
      (s.id === "galton-board" && !(v.n >= 3 && v.n <= 8)) ||
      (s.id === "sandwich-limiting" && ["A", "B", "a", "b"].some((k) => v[k] !== s.params[k].default)) ||
      (s.id === "doubling-jar" && (outputs.N ?? 0) > 36)
    )
      return "Geometry mismatch";
    if (s.id === "trail-on-hill" && (outputs.residual ?? 1) > 1e-5) return "Constraint mismatch";
    for (const [key, p] of derived) {
      const expected = outputs[key]!;
      for (const symbol of p.symbols) {
        const name = plain(symbol);
        if (!/^[\p{L}\d]+$/u.test(name)) continue;
        if (results(lines, name).some((n) => !agrees(n, expected))) return "Solution mismatch: " + key;
      }
    }
  }
  const checked = s.check(v, variant);
  if (checked && !checked.ok) return checked.detail;
  if (s.id === "water-circuit") {
    const expected = s.derive(v, variant);
    if (!Number.isFinite(expected.flow)) return "Incomplete circuit";
    for (const m of plain(work).matchAll(
      /(?:^|[^\p{L}\d])(I[123]?|Req)\s*[=≈]\s*(?:[\d.]+\s*\/\s*[\d.]+\s*=\s*)?([\d.]+)\s*(mA|A|kΩ|Ω)/gu,
    )) {
      const scale = m[3] === "mA" ? 0.001 : m[3] === "kΩ" ? 1000 : 1;
      const target = expected[m[1] === "Req" ? "req" : "flow" + m[1].slice(1)];
      if (target != null && !agrees(m[2]!, target / scale)) return "Solution mismatch";
    }
  }
  return null;
}

// These scenes use a particular function or field. A grounded point alone
// cannot establish which function the student is looking at.
export function presetMatches(id: string, variant: string, page: string) {
  const model = law(page);
  const lines = page.split(/[\n;]/).map((line) =>
    plain(line)
      .toLowerCase()
      .replace(/\s+|[·*]/g, ""),
  );
  const has = (pattern: RegExp) => lines.some((line) => pattern.test(line));
  switch (id) {
    case "zoom-lens-tangent":
      return model === (variant === "sine" ? "sin" : "square");
    case "speedometer-odometer":
      return model === "linearSpeed";
    case "bread-slices-volume":
      return has(/=1\+x-x2(?:$|[.,])/);
    case "hiking-map":
      return has(/=1-x2-y2(?:$|[.,])/);
    case "trail-on-hill":
      return has(/f\(x,y\)=x(?:$|[.,])/) && has(/x2\+y2=/);
    case "car-prediction-taylor":
      return model === variant && has(/maclaurin|(?:x0|centro|center|a)=0(?:$|[.,])/);
    case "paddle-wheel":
      return variant === "rotation" ? has(/=\(-y,x,0\)/) : has(/=\(x,y,z\)/);
    case "energy-stairs":
      return has(/hidrogenio|hydrogen|balmer|lyman|paschen/);
    default:
      return true;
  }
}
