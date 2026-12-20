import type { MetaphorSpec, ParamSpec, Quantity, MetaphorState, MetaphorFrame } from "./types";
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
export function spec(
  def: Omit<MetaphorSpec, "check" | "derive" | "simulate"> & {
    calculate: Formula;
    animate: (state: MetaphorState, action: string, u: number, linear: number) => MetaphorFrame["parts"];
  },
): MetaphorSpec {
  const { calculate, animate, ...meta } = def;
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
