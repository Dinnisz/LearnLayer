import type { MetaphorSpec } from "./types";
import type { Values } from "./spec";
import { plain } from "./binding";
export function invariantFailure(s: MetaphorSpec, v: Values, variant: string, work: string) {
  if (s.tier === "Q" && !["water-circuit", "bucket-rate"].includes(s.id)) {
    const outputs = s.derive(v, variant);
    const derived = Object.entries(s.params).filter(([, p]) => p.role === "derived");
    if (
      derived.some(([k, p]) => {
        const n = outputs[k];
        return n == null || n < p.domain[0] || n > p.domain[1];
      })
    )
      return "Incomplete or undefined relation";
    if (s.id === "trail-on-hill" && (outputs.residual ?? 1) > 1e-5) return "Constraint mismatch";
    for (const [key, p] of derived) {
      const expected = outputs[key]!;
      for (const symbol of p.symbols) {
        const name = plain(symbol);
        if (!/^[\p{L}\d]+$/u.test(name)) continue;
        const pattern = new RegExp(
          "(?:^|[^\\p{L}\\d])" + name + "\\s*[=≈]\\s*([-+]?\\d+(?:\\.\\d+)?(?:e[+-]?\\d+)?)",
          "gu",
        );
        for (const m of plain(work).matchAll(pattern)) {
          if (Math.abs(Number(m[1]) - expected) > Math.max(1e-9, 0.01 * Math.abs(expected)))
            return "Solution mismatch: " + key;
        }
      }
    }
  }
  const checked = s.check(v, variant);
  if (checked && !checked.ok) return checked.detail;
  if (s.id === "water-circuit") {
    const expected = s.derive(v, variant);
    if (expected.flow === undefined) return "Incomplete circuit";
    for (const m of plain(work).matchAll(
      /(?:^|[^\p{L}\d])(I[123]?|Req)\s*[=≈]\s*(?:[\d.]+\s*\/\s*[\d.]+\s*=\s*)?([\d.]+)\s*(mA|A|kΩ|Ω)/gu,
    )) {
      const actual = Number(m[2]) * (m[3] === "mA" ? 0.001 : m[3] === "kΩ" ? 1000 : 1);
      const target = expected[m[1] === "Req" ? "req" : "flow" + m[1].slice(1)];
      if (target != null && Math.abs(actual - target) > 0.01 * Math.abs(target)) return "Solution mismatch";
    }
  }
  return null;
}

// These scenes use a particular function or field. A grounded point alone
// cannot establish which function the student is looking at.
export function presetMatches(id: string, variant: string, page: string) {
  const lines = page.split(/[\n;]/).map((line) =>
    plain(line)
      .toLowerCase()
      .replace(/\s+|[·*]/g, ""),
  );
  const has = (pattern: RegExp) => lines.some((line) => pattern.test(line));
  switch (id) {
    case "zoom-lens-tangent":
      return variant === "sine" ? has(/=(sin|sen)\(x\)(?:$|[.,])/) : has(/=x2(?:$|[.,])/);
    case "speedometer-odometer":
      return has(/v\(([tx])\)=2\1(?:$|[.,])/);
    case "bread-slices-volume":
      return has(/=1\+x-x2(?:$|[.,])/);
    case "hiking-map":
      return has(/=1-x2-y2(?:$|[.,])/);
    case "trail-on-hill":
      return has(/f\(x,y\)=x(?:$|[.,])/) && has(/x2\+y2=/);
    case "car-prediction-taylor":
      return (
        (variant === "sin" ? has(/(?:sin|sen)\(x\)(?:$|[.,])/) : has(/(?:exp\(x\)|ex)(?:$|[.,])/)) &&
        has(/maclaurin|(?:x0|centro|center|a)=0(?:$|[.,])/)
      );
    case "paddle-wheel":
      return variant === "rotation" ? has(/=\(-y,x,0\)/) : has(/=\(x,y,z\)/);
    case "energy-stairs":
      return has(/hidrogenio|hydrogen|balmer|lyman|paschen/);
    default:
      return true;
  }
}
