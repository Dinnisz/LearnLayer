import type {
  MetaphorSpec,
  ParamSpec,
  Quantity,
  MetaphorState,
  MetaphorFrame,
  PartSpec,
  MappingRow,
  BreakSpec,
} from "./types";
import { easeInOut } from "./motion";
export type Values = Record<string, number>;
export const clamp = (n: number, min = 0, max = 1) => Math.max(min, Math.min(max, n));
export const param = (
  quantity: Quantity,
  unit: string,
  symbols: string,
  value: number,
  min = 0,
  max = 1e12,
  derived = false,
): ParamSpec => ({
  quantity,
  unit,
  symbols: symbols.split("|"),
  default: value,
  domain: [min, max],
  visual: { min: 0.15, max: 1, scale: quantity === "resistance" ? "log" : "linear" },
  role: derived ? "derived" : "input",
});
type Formula = (values: Values, variant: string) => Values;
// The translation keys follow the scene's id and its parts' ids, so a scene names them only when they differ: «metaphor.<id>.title»,
// «metaphor.<id>.<part>.thing» and «.concept», «metaphor.<id>.breaks.<break>.card». Written once here, not 1 100 times.
type Keyed<T, K extends keyof T> = Omit<T, K> & Partial<Pick<T, K>>;
export function spec(
  def: Omit<MetaphorSpec, "check" | "derive" | "simulate" | "titleKey" | "parts" | "mapping" | "breaks"> & {
    titleKey?: string;
    parts: readonly Keyed<PartSpec, "labelKey">[];
    mapping: readonly (MappingRow | { part: string; param: string | null })[];
    breaks: readonly Keyed<BreakSpec, "cardKey">[];
    calculate: Formula;
    animate: (state: MetaphorState, action: string, u: number, linear: number) => MetaphorFrame["parts"];
  },
): MetaphorSpec {
  const { calculate, animate, ...rest } = def;
  const key = "metaphor." + def.id + ".";
  const meta = {
    ...rest,
    titleKey: def.titleKey ?? key + "title",
    parts: def.parts.map((p) => ({ ...p, labelKey: p.labelKey ?? key + p.id + ".thing" })),
    mapping: def.mapping.map((m) =>
      "part" in m ? { thingKey: key + m.part + ".thing", conceptKey: key + m.part + ".concept", param: m.param } : m,
    ),
    breaks: def.breaks.map((b) => ({ ...b, cardKey: b.cardKey ?? key + "breaks." + b.id + ".card" })),
  };
  function derive(values: Partial<Values>, variant = def.variants[0]) {
    const result = calculate(values as Values, variant);
    return Object.fromEntries(Object.entries(result).filter(([, n]) => Number.isFinite(n)));
  }
  return {
    ...meta,
    derive,
    check(values, variant) {
      const expected = derive(values, variant);
      const keys = Object.keys(expected).filter((k) => values[k] !== undefined);
      const bad = keys.find((k) => Math.abs(values[k]! - expected[k]) > Math.max(1e-10, 0.01 * Math.abs(expected[k])));
      return keys.length ? { ok: !bad, detail: bad ?? "" } : null;
    },
    simulate(state, action, t) {
      const u = clamp(t / (def.actions.find((a) => a.id === action)?.seconds ?? 3));
      return { parts: animate(state, action, easeInOut(u), u), settled: u >= 1 };
    },
  };
}
export function initial(
  s: MetaphorSpec,
  variant = s.variants[0],
  values: Values = {},
  readouts: Record<string, string> = {},
): MetaphorState {
  const inputs = { ...Object.fromEntries(Object.entries(s.params).map(([k, p]) => [k, p.default])), ...values };
  return { values: { ...inputs, ...s.derive(inputs, variant) } as Values, variant, readouts };
}
