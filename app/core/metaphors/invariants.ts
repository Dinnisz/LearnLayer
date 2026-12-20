import type { MetaphorSpec } from "./types";
import type { Values } from "./spec";
import { plain } from "./binding";
export function invariantFailure(s: MetaphorSpec, v: Values, variant: string, work: string) {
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
