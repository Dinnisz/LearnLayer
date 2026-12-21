import type { ActionSpec, MetaphorSpec } from "./types";
import { initial } from "./spec";

// Infer movement from the same pure poses used by WebGL. Expose identifiers, never
// the preview's numeric labels, so the model cannot confuse them with exercise data.
const guides = new WeakMap<ActionSpec, string>();
export function guide(s: MetaphorSpec, a: ActionSpec) {
  const cached = guides.get(a);
  if (cached) return cached;
  const state = initial(s);
  const sample = (u: number) => s.simulate(state, a.id, u * a.seconds).parts;
  const stops = a.phases ?? [0, 0.4, 0.8, 1];
  const phases = stops.slice(1).map((end, i) => {
    const start = stops[i],
      first = sample(start),
      mid = sample((start + end) / 2),
      last = sample(end);
    const changes = new Set<string>();
    for (const [id, p] of Object.entries(mid)) {
      const name = id.split(".")[0];
      if (!s.parts.some((part) => part.id === name)) continue;
      for (const key of Object.keys(p) as (keyof typeof p)[]) {
        const values = [first[id]?.[key], p[key], last[id]?.[key]].map(String);
        if (new Set(values).size > 1) {
          changes.add(name + "." + key);
          break;
        }
      }
    }
    return Math.round(end * 100) + "% " + ([...changes].slice(0, 2).join("+") || "hold");
  });
  const result = phases.join(", ");
  guides.set(a, result);
  return result;
}
