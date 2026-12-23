import { latexToUnicode } from "../math/latexText";
import { isUnitWord } from "../math/units";
import type { AnalogyDeclaration, ParamSpec } from "./types";
export type Binding = AnalogyDeclaration["bindings"][number];
export const plain = (s: string) =>
  latexToUnicode(s.replace(/\\varepsilon/g, "ε").replace(/\\Omega/g, "Ω"))
    .normalize("NFKD")
    .replace(/[\p{M}_{}$^]/gu, "")
    .replace(/−/g, "-")
    .replace(/μ/g, "µ")
    .replace(/(\d),(?=\d)/g, "$1.")
    .replace(/\s+/g, " ")
    .trim();
const prefixes: Record<string, number> = {
  m: 1e-3, c: 1e-2, d: 1e-1, k: 1e3, M: 1e6, G: 1e9, n: 1e-9, p: 1e-12, µ: 1e-6, u: 1e-6, h: 1e2,
}; // prettier-ignore
/** Units exercises write that are not the scene's own, as [what they measure, how much of its base unit they are]. */
const known: Record<string, readonly [string, number]> = Object.fromEntries(
  (
    [
      ["time", 1, "s segundo segundos second seconds"],
      ["time", 60, "min minuto minutos minute minutes"],
      ["time", 3600, "h hora horas hour hours"],
      ["time", 86400, "d dia dias day days"],
      ["time", 604800, "semana semanas week weeks"],
      ["time", 31557600, "a ano anos year years"],
      ["mass", 1, "kg quilograma quilogramas"],
      ["mass", 1e-3, "g grama gramas gram grams"],
      ["length", 1, "m metro metros metre metres"],
      ["length", 1e-2, "cm"],
      ["length", 1e-3, "mm"],
      ["length", 1e3, "km"],
      ["area", 1, "m2"],
      ["area", 1e-4, "cm2"],
      ["volume", 1, "m3"],
      ["volume", 1e-3, "L l litro litros litre litres dm3"],
      ["volume", 1e-6, "mL ml cm3"],
      ["energy", 1, "J"],
      ["energy", 1e3, "kJ"],
      ["speed", 1, "m/s"],
      ["speed", 1 / 3.6, "km/h"],
      ["acceleration", 1, "m/s2"],
      ["flow", 1, "m3/s"],
      ["flow", 1e-3, "L/s l/s"],
      ["flow", 1e-3 / 60, "L/min l/min"],
      ["flow", 1e-3 / 3600, "L/h l/h"],
      ["flow", 1 / 60, "m3/min"],
      ["flow", 1 / 3600, "m3/h"],
      ["pressure", 1, "Pa"],
      ["pressure", 1e3, "kPa"],
      ["pressure", 101325, "atm"],
      ["molarEnergy", 1, "kJ/mol"],
      ["molarEnergy", 1e-3, "J/mol"],
      ["angle", 1, "° º graus degrees"],
      ["inertia", 1, "kg·m2 kgm2"],
      ["price", 1, "€ euro euros"],
    ] as const
  ).flatMap(([kind, size, names]) => names.split(" ").map((name) => [name, [kind, size]] as const)),
);
/** How many of the scene's `unit` one `raw` is; undefined when they do not measure the same thing. */
export function factor(raw: string, unit: string): number | undefined {
  const wanted = plain(unit);
  if (unit === "") {
    if (raw === "%") return 0.01;
    // «500 bactérias», «200 espiras»: counted things, not a unit of measure.
    return raw === "" || (!known[raw] && !isUnitWord(raw) && !raw.includes("/")) ? 1 : undefined;
  }
  if (raw === unit || wanted === raw || (unit === "1/min" && ["min-1", "/min"].includes(raw))) return 1;
  const from = known[raw],
    to = known[wanted];
  if (from && to) return from[0] === to[0] ? from[1] / to[1] : undefined;
  return isUnitWord(raw) && raw.slice(1) === unit ? prefixes[raw[0]] : undefined;
}
export function within(p: ParamSpec, n: number) {
  return (
    Number.isFinite(n) &&
    n >= p.domain[0] &&
    n <= p.domain[1] &&
    (p.quantity !== "count" || Number.isInteger(n) || p.role === "derived")
  );
}
/** Units written out, as Portuguese and English statements do: «15 litros por minuto» is 15 L/min. */
const written: readonly [RegExp, string][] = [
  [/(?<=\d\s*)(?:litros?|lit(?:er|re)s?)\b/giu, "L"],
  [/(?<=\d\s*)(?:metros?|met(?:er|re)s?)\b/giu, "m"],
  [/(?<=\d\s*)(?:minutos?|minutes?)\b/giu, "min"],
  [/(?<=\d\s*)(?:segundos?|seconds?)\b/giu, "s"],
  [/(?<=\d\s*)(?:horas?|hours?)\b/giu, "h"],
  [/(?<=\d\s*(?:L|m))\s+(?:por|per)\s+(?:minuto|minute)\b/gu, "/min"],
  [/(?<=\d\s*(?:L|m))\s+(?:por|per)\s+(?:segundo|second)\b/gu, "/s"],
];
const withUnits = (text: string) => written.reduce((t, [words, unit]) => t.replace(words, unit), text);
/** A unit alone, the same way: «minutos» is min. */
const unitOf = (unit: string) => withUnits("1 " + plain(unit)).slice(2);
const close = (a: number, b: number) => Math.abs(a - b) <= Math.max(1e-12, Math.abs(b) * 1e-6);
/** A quantity as an exercise prints it: the number, then its unit or the thing it counts. */
const quantity =
  /(?<![\p{L}\d.])([-+]?\d+(?:\.\d+)?(?:\/\d+(?![\d.]))?(?:e[+-]?\d+)?)\s*(kg\s?[·.*]?\s?m2(?:\/s)?|1\/min|min-1|\/min|[\p{L}°ºΩµ%€]+\d*(?:\/[\p{L}]+\d*)?)?/giu;
const numeric = (text: string) => {
  const [top, bottom] = text.split("/");
  return bottom ? Number(top) / Number(bottom) : Number(text);
};
/** «3 × 10⁸» as one number. */
export const powers = (text: string) =>
  text.replace(
    /(\d)\s*[×x·*]\s*10\s*\^?\s*\{?\s*([-−]?[\d⁰¹²³⁴⁵⁶⁷⁸⁹⁻]+)\}?/gu,
    (_all, digit: string, power: string) => digit + "e" + power.normalize("NFKD").replace("−", "-"),
  );
/**
 * The value of `b` in the scene's own unit, when the page prints it; null when it does not. The model may give it in
 * the exercise's unit («8 dias») or the scene's (691 200 s). With `shown`, how the exercise wrote the unit.
 */
export function ground(
  b: Binding,
  p: ParamSpec,
  page: string,
): { value: number; shown: [number, string] | null } | null {
  if (b.value === null || !Number.isFinite(b.value)) return null;
  const symbol = withUnits(plain(b.symbol)),
    text = withUnits(plain(powers(page)));
  if (symbol.length > 64) return null;
  const literal = /^[-+]?\d/.test(symbol);
  const named = !literal && !!symbol && p.symbols.some((s) => plain(s).toLowerCase() === symbol.toLowerCase());
  const own = b.unit ? factor(unitOf(b.unit).replace(/\s/g, ""), p.unit) : 1;
  const candidates = [b.value, ...(own === undefined ? [] : [b.value * own])];
  for (const match of text.matchAll(quantity)) {
    const raw = (match[2] ?? "").replace(/\s/g, "").replace(/^kg[.*]?m2/, "kg·m2");
    const before = text
      .slice(0, match.index)
      .trimEnd()
      .replace(/\s*(?:=|≈|:|de|is)\s*$/i, "");
    const beside =
      named &&
      before.toLowerCase().endsWith(symbol.toLowerCase()) &&
      !/[\p{L}\d]/u.test(before.at(-symbol.length - 1) ?? "");
    const n = numeric(match[1]);
    let f = factor(raw, p.unit);
    // «n = 2 e m = 3»: the word after a bare number is not its unit. Beside its symbol a number needs none.
    if (f === undefined && (p.unit === "" || (beside && !raw))) f = beside ? 1 : undefined;
    if (f === undefined) continue;
    const value = n * f;
    if (!within(p, value)) continue;
    // A bare number says nothing by itself: it needs its symbol, or to be the very text the model quoted.
    if (p.unit === "" && !beside && !(literal && close(numeric(symbol.replace(/\s*[^\d./e+-].*$/u, "")), n))) continue;
    if (!candidates.some((c) => close(c, value) || (b.unit && close(c, n) && close(b.value!, n)))) continue;
    return { value, shown: raw && f !== 1 ? [1 / f, match[2]!.trim()] : null };
  }
  return null;
}
export const grounded = (b: Binding, p: ParamSpec, page: string) => ground(b, p, page) !== null;
