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
const prefixes: Record<string, number> = { m: 1e-3, k: 1e3, M: 1e6, G: 1e9, n: 1e-9, p: 1e-12, µ: 1e-6, u: 1e-6 };
function factor(raw: string, unit: string) {
  if (unit === "" && ["e", "and", "com", "para", "ou"].includes(raw)) return 1;
  if (raw === unit || plain(unit) === raw || (unit === "1/min" && ["min-1", "/min"].includes(raw))) return 1;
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
export function grounded(b: Binding, p: ParamSpec, page: string) {
  if (b.value === null || !within(p, b.value) || (b.unit && plain(b.unit) !== plain(p.unit))) return false;
  const symbol = plain(b.symbol),
    text = plain(page);
  if (!symbol || symbol.length > 64) return false;
  const literal = /^[-+]?\d/.test(symbol);
  if (!literal && !p.symbols.some((s) => plain(s).toLowerCase() === symbol.toLowerCase())) return false;
  for (const match of text.matchAll(
    /(?<![\p{L}\d.])([-+]?\d+(?:\.\d+)?(?:e[+-]?\d+)?)\s*(kg·m2(?:\/s)?|1\/min|min-1|\/min|[\p{L}°Ωµ%€]+\d*(?:\/[\p{L}]+\d*)?)?/giu,
  )) {
    const before = text
      .slice(0, match.index)
      .trimEnd()
      .replace(/\s*(?:=|≈|:|de|is)\s*$/i, "");
    if (
      literal
        ? plain(match[0]) !== symbol
        : !before.toLowerCase().endsWith(symbol.toLowerCase()) || /[\p{L}\d]/u.test(before.at(-symbol.length - 1) ?? "")
    )
      continue;
    const f = factor(match[2] ?? "", p.unit);
    if (f !== undefined && Math.abs(Number(match[1]) * f - b.value) <= Math.max(1e-12, Math.abs(b.value) * 1e-7))
      return true;
  }
  return false;
}
