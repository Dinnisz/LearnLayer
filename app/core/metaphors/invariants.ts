import type { MetaphorSpec } from "./types";
import type { Values } from "./spec";
import { law } from "./evidence";
import { factor, plain, powers } from "./binding";
/**
 * What an exercise leaves unsaid because every student takes it so: a horizontal throw has no angle, a body let go on
 * a slope ends at its foot. Nothing here is a number the lesson says or shows; the scene only needs it to be drawn.
 */
export function assumed(id: string, page: string): Values {
  switch (id) {
    case "two-balls-drop":
      return /horizontal|queda|largad|dropped|fall/i.test(page) ? { angle: 0, g: 9.81, v: 4 } : {};
    case "ball-landscape":
      return /atrito|frictionless|without friction/i.test(page) ? { friction: 0, h: 0, g: 9.81, mass: 1 } : {};
    case "piston-ac":
      return { R: 4, f: 50 };
    case "flywheel-inductor":
      return { R: 4, rate: 3 };
    case "spring-mass":
      return { amplitude: 0.5 };
    case "hiking-map":
      return { angle: 30 };
    case "half-cake-series":
      return { n: 4 };
    case "graph-sheet-moves":
      return { k: 1, a: 0, b: 1, c: 0 };
    default:
      return {};
  }
}

/** Scenes whose drawing is itself the answer (a molecule, an occupancy): another example would be a wrong answer. */
const exact = new Set(["balloons-vsepr", "orbital-hotel", "water-circuit"]);
/** Scenes that end on which of the exercise's things runs out: the question itself, while the student is solving it. */
export const tellsAnswer = new Set(["sandwich-limiting"]);
/** Scenes drawn on one curve or field that still tell the truth about others of the same kind. */
const alike: Record<string, RegExp> = {
  "zoom-lens-tangent": /x\s*(?:²|\^\{?2|2\b)/,
  "speedometer-odometer": /(?!)/,
  "bread-slices-volume": /./,
  "hiking-map": /[xy]\s*(?:²|\^\{?2|2\b)/,
  "trail-on-hill": /x\s*(?:²|\^\{?2|2)\s*\+\s*y\s*(?:²|\^\{?2|2)\s*=/,
  "paddle-wheel": /\(\s*[-−]\s*\d*\s*y\s*,\s*\d*\s*x\s*,\s*0\s*\)/,
};
/** The scene's example turned the way the exercise goes, where its shape depends on it. */
export function example(s: MetaphorSpec, page: string, v: Values): Partial<Values> {
  // Which skater is the lighter one is what the sentences are about.
  if (s.id === "ice-skaters-push") return v.m1 > 0 && v.m2 > 0 ? { m1: v.m1, m2: v.m2 } : {};
  if (s.id !== "gears-transformer") return {};
  if (v.Np > 0 && v.Ns > 0) return { Np: v.Np, Ns: v.Ns };
  const turns = [...plain(page).matchAll(/(\d+(?:\.\d+)?)\s*(?:espiras|voltas|turns)/giu)].map((m) => Number(m[1]));
  const coil = (name: string) => Number(new RegExp(name + "\\s*=\\s*(\\d+(?:\\.\\d+)?)").exec(plain(page))?.[1]);
  const volts = [...plain(page).matchAll(/(\d+(?:\.\d+)?)\s*V(?![\p{L}\d])/gu)].map((m) => Number(m[1]));
  const lowers =
    /abaixador|baixar|reduz\w* a tensao|step-?down|lower the voltage/i.test(plain(page)) ||
    (volts.length > 1 && volts[0]! > volts[1]!) ||
    (turns.length > 1 && turns[0]! > turns[1]!) ||
    coil("Np") > coil("Ns");
  return lowers ? { Np: s.params.Ns!.default, Ns: s.params.Np!.default } : {};
}
/** The queue only moves with operations: when the exercise's are not confirmed, three unnamed people come and two go. */
export function exampleOps(s: MetaphorSpec, variant: string): { items: string[]; ops: string[] } | null {
  if (s.id !== "restaurant-queue" || variant === "rates") return null;
  const [enter, leave] = variant === "lifo" ? ["push", "pop"] : ["enqueue", "dequeue"];
  return { items: [], ops: [`${enter} A`, `${enter} B`, leave!, `${enter} C`, leave!] };
}
/** Whether the scene's own example would tell the student something false about this exercise. */
export function contradicts(s: MetaphorSpec, reason: string, page: string): boolean {
  // A circuit of the right shape, without its numbers, gives nothing away and tells nothing false.
  if (s.id === "water-circuit" && (reason === "Idea only" || reason === "Missing voltage")) return false;
  if (exact.has(s.id)) return true;
  if (/mismatch: |Topology|Negative volume|Constraint|Invalid interval/.test(reason)) return true;
  // The band stretches the same way whichever formula the solution used (simple or midpoint): only the number differs.
  if (s.id === "rubber-band-elasticity" && reason === "elasticity") return false;
  if (s.params[reason]) return true;
  if (reason !== "Unconfirmed model") return false;
  if (s.id === "speedometer-odometer") {
    // The dial only rises: a speed that grows from rest, as t, t² or 3t² do.
    const rhs = /v\s*\(\s*t\s*\)\s*=\s*([^;,.\n]*)/.exec(page)?.[1];
    return rhs !== undefined && (!/t/.test(rhs) || /[-−/]|sen|sin|cos/.test(rhs));
  }
  return !(alike[s.id]?.test(page) ?? false);
}

/** The exercise may call «E1» what the scene calls «E»: one of the scene's own values under another name. */
export const renamed = (values: Partial<Values>, n: number) =>
  Object.values(values).some((own) => own !== undefined && Math.abs(own - n) <= 0.02 * Math.abs(own));

/**
 * «A 500 kg cannon fires a 5 kg shell at 200 m/s»: the speed given is the second body's. The first body's speed, when
 * the solution confirms that reading and not the other one; null otherwise.
 */
export function firstSpeed(s: MetaphorSpec, variant: string, v: Values, work: string): number | null {
  if (s.id !== "ice-skaters-push" || variant !== "push" || !(v.m1 > 0 && v.m2 > 0 && v.v) || v.m1 === v.m2) return null;
  const own = (v.m2 * v.v) / v.m1;
  const stated = (n: number) => confirmedBySolution({ v2: n }, work, Object.values(v));
  return stated(own) && !stated((v.m1 * v.v) / v.m2) ? own : null;
}

/** The number a line of the solution ends on: «E1 = 0,1 × 50 000 = 5000 kJ» gives 5000 kJ. Null when it is not one. */
function result(chain: string, unit: string): number | null {
  const last = chain.split(/[=≈]/).at(-1)!.trim();
  const m = /^([-+]?\d+(?:\.\d+)?(?:e[+-]?\d+)?)\s*([\p{L}°ºΩµ%€][\p{L}\d/·°%]*)?\s*[.;,)]?$/u.exec(last);
  if (!m) return null;
  const f = m[2] ? factor(m[2], unit) : 1;
  return f === undefined ? null : Number(m[1]) * f;
}

export function invariantFailure(s: MetaphorSpec, v: Values, variant: string, work: string) {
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
      (s.id === "galton-board" && v.n !== s.params.n.default) ||
      (s.id === "sandwich-limiting" && ["A", "B", "a", "b"].some((k) => v[k] !== s.params[k].default)) ||
      (s.id === "doubling-jar" && (outputs.N ?? 0) > 36)
    )
      return "Geometry mismatch";
    if (s.id === "trail-on-hill" && (outputs.residual ?? 1) > 1e-5) return "Constraint mismatch";
    // An input measured in the same unit may be what the line is about («E1» for the producers); a bare number is not.
    const alikeInputs = (unit: string): Partial<Values> =>
      unit ? Object.fromEntries(Object.entries(v).filter(([k]) => s.params[k]?.unit === unit)) : {};
    for (const [key, p] of derived) {
      const expected = outputs[key]!;
      for (const symbol of p.symbols) {
        const name = plain(symbol);
        if (!/^[\p{L}\d]+$/u.test(name)) continue;
        const pattern = new RegExp("(?:^|[^\\p{L}\\d])" + name + "\\s*[=≈]\\s*(.+)$", "u");
        for (const line of work.split(/\n|;/)) {
          const chain = pattern.exec(plain(powers(line)))?.[1];
          const stated = chain === undefined ? null : result(chain, p.unit);
          if (stated !== null && renamed({ ...alikeInputs(p.unit), ...outputs }, stated)) continue;
          if (stated !== null && Math.abs(stated - expected) > Math.max(1e-9, 0.02 * Math.abs(expected)))
            return "Solution mismatch: " + key;
        }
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

/** Whether one of the scene's results is written in the solution, in its own unit or a usual multiple of it. */
const multiples = new Set([0, 2, 3, 6, 9]);
export function confirmedBySolution(results: Partial<Values>, work: string, given: number[] = []): boolean {
  const text = plain(powers(work));
  const written = [...text.matchAll(/\d+(?:\.\d+)?(?:e[+-]?\d+)?/g)].map((m) => Number(m[0]));
  // Exact values: «√3/2», «8/5».
  for (const m of text.matchAll(/(√?)\(?(\d+(?:\.\d+)?)\)?\s*\/\s*\(?(\d+(?:\.\d+)?)/g))
    written.push((m[1] ? Math.sqrt(Number(m[2])) : Number(m[2])) / Number(m[3]));
  return Object.values(results).some((own) => {
    if (own === undefined || !Number.isFinite(own)) return false;
    if (own === 0) return written.includes(0);
    return written.some((n) => {
      // A number of the statement confirms nothing in another unit: 200 m/s is not a result of 20 000 m/s.
      if (given.includes(n)) return Math.abs(n - Math.abs(own)) <= 0.02 * n;
      const steps = Math.log10(n / Math.abs(own));
      return n > 0 && multiples.has(Math.abs(Math.round(steps))) && Math.abs(steps - Math.round(steps)) < 0.009;
    });
  });
}
