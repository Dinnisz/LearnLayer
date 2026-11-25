// The sums a step writes out, done again by the app. «3,00 × 10^{-2} / 3,162 × 10^{-5} ≈ 9,5 × 10^2 m³ ou 9,5 × 10^4
// dm³» gave an answer 100 times too large and no check to catch it (live test 2026-11-23, FQA 2026 5.1). Only sides
// that are numbers, units set aside, are compared; a conversion by a power of 1000 (dm³ ↔ m³, g ↔ kg) or of 100 into
// a percentage is a change of unit, not a slip.

import { evaluate, tryParseExpression } from "../math/expression";

const relation = /\\approx|\\simeq|≈|=/u;
const tolerance = 0.05;

/** A side's number and its unit, or null when it isn't a number (names, functions, a sentence). */
function numberOf(side: string): { value: number; unit: string } | null {
  let text = side
    // Thousands set apart by a thin space, the Portuguese way («30\,240», «8\,736»): one number. Read as two, every
    // count of MatA 2026 6 «failed» and a right answer went to the stronger model (installed app, 2026-11-24).
    .replace(/(\d)(?:\\[,;: ]|~|[\u00a0\u2009\u202f])(?=\d{3}(?!\d))/gu, "$1")
    .replace(/\\left|\\right/gu, "")
    .replace(/\\(?:cdot|times)/gu, "*")
    .replace(/\{,\}/gu, ".")
    .replace(/(\d),(\d)/gu, "$1.$2")
    .replace(/\\[,;:! ]|~/gu, " ")
    .replace(/−/gu, "-")
    .replace(/×/gu, "*")
    // Powers before fractions: «\frac{3 × 10^{-2}}{…}» has braces inside its own.
    .replace(/(\d|\))\s*\^\{([-−]?[\d.]+)\}/gu, "$1^($2)");
  for (let round = 0; round < 4; round += 1)
    text = text.replace(/\\[dt]?frac\{([^{}]*)\}\{([^{}]*)\}/gu, "(($1)/($2))");
  // The unit at the end: \text{…}, \mathrm{…} or letters, each with its power.
  const unitPattern = /((?:\s*(?:\\(?:text|mathrm)\{[^{}]*\}|[a-zA-Zµ°%]+|\\%)(?:\^\{?[-−]?\d+\}?|[²³])?)+)\s*\.?\s*$/u;
  const found = unitPattern.exec(text);
  const unit = found ? found[1]!.replace(/\\(?:text|mathrm)\{([^{}]*)\}/gu, "$1").replace(/\s+/gu, "") : "";
  let number = (found ? text.slice(0, found.index) : text).trim();
  number = number.replace(/\^\{([^{}]*)\}/gu, "^($1)").replace(/[{}]/gu, "");
  if (!/\d/u.test(number) || !/^[\d.+\-*/^()\s]+$/u.test(number)) return null;
  const parsed = tryParseExpression(number);
  if (!parsed) return null;
  const value = evaluate(parsed, {});
  return Number.isFinite(value) ? { value, unit } : null;
}

/** The alternatives a side offers («9,5 × 10^2 m³ ou 9,5 × 10^4 dm³»). */
function alternatives(side: string): string[] {
  return side.split(/\\text\{\s*(?:ou|or)\s*\}|\s(?:ou|or)\s/u).map((piece) => piece.trim());
}

/** A change of unit, not a slip: a power of 1000, or 100 into or out of a percentage. */
function isUnitChange(ratio: number, units: string): boolean {
  const exponent = Math.log10(ratio);
  const near = (target: number) => Math.abs(exponent - target) < 0.02;
  if ([3, 6, 9, -3, -6, -9].some(near)) return true;
  return units.includes("%") && (near(2) || near(-2));
}

export const StepArithmetic = {
  /** A side's number (its unit set aside), or null when it isn't one. */
  value(side: string): number | null {
    return numberOf(side)?.value ?? null;
  },

  /** A side as a number and its unit (exported for the tests). */
  numberOf,
  /** The first written-out sum that doesn't hold, as «left ≟ right»; null when every one checked holds. */
  slip(latex: string): string | null {
    const lines = latex.replace(/\\(?:begin|end)\{[a-z*]+\}/gu, " ").split(/\\\\(?:\[[^\]]*\])?|\n|&/u);
    for (const line of lines) {
      const sides = line.split(relation).map((side) => side.trim());
      for (let index = 0; index + 1 < sides.length; index += 1) {
        const left = numberOf(sides[index]!);
        if (!left) continue;
        for (const option of alternatives(sides[index + 1]!)) {
          const right = numberOf(option);
          if (!right) continue;
          // Two units that differ and are both written: a conversion the app can't weigh.
          if (left.unit !== "" && right.unit !== "" && left.unit !== right.unit) continue;
          const scale = Math.max(Math.abs(left.value), Math.abs(right.value));
          if (scale === 0 || Math.abs(left.value - right.value) <= tolerance * scale) continue;
          if (
            left.value !== 0 &&
            right.value / left.value > 0 &&
            isUnitChange(right.value / left.value, left.unit + right.unit)
          )
            continue;
          return `${sides[index]} ≟ ${option}`;
        }
      }
    }
    return null;
  },
};
