// The sums a step writes out, done again by the app. «3,00 × 10^{-2} / 3,162 × 10^{-5} ≈ 9,5 × 10^2 m³ ou 9,5 × 10^4
// dm³» gave an answer 100 times too large and no check to catch it (live test 2026-11-23, FQA 2026 5.1). Only sides
// that are numbers, units set aside, are compared; a conversion by a power of 1000 (dm³ ↔ m³, g ↔ kg) or of 100 into
// a percentage is a change of unit, not a slip.

import { evaluate, tryParseExpression } from "../math/expression";
import { MatrixBlocks } from "./matrixBlocks";

const relation = /\\approx|\\simeq|≈|=/u;
const tolerance = 0.05;
/**
 * A unit the app knows, with an SI prefix: «m», «dm», «kg», «mol», «kPa», «°C». Letters that aren't one are names
 * («\frac{1}{2}\, a\, t^{2}», «0 \text{ou} x»): such a side is a formula, not a number (2026-11-24, saved
 * answers flagged with every sum right).
 */
const knownUnit =
  /^(?:[pnµμumcdhkMG]?(?:m|g|s|mol|L|l|N|J|W|V|A|Ω|C|F|H|T|Pa|Hz|K|eV|cal|bar|atm|rad|Wh)|min|h|dm|°C?|%|ºC?)$/u;

/** Whether the unit read at a side's end is units only, each word one `knownUnit`. */
function isUnit(written: string): boolean {
  const words = written
    .replace(/\\(?:text|mathrm)\{([^{}]*)\}/gu, " $1 ")
    .replace(/\^\{?[-−]?\d+\}?|[²³]|\\%/gu, (power) => (power === "\\%" ? " % " : " "))
    .split(/[\s·.*/]+/u)
    .filter((word) => word !== "");
  return words.length > 0 && words.every((word) => knownUnit.test(word));
}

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
    // «30\,240», «1{,}628\,894\,6»: a thin space between digits groups them, it doesn't part two numbers.
    .replace(/(\d)(?:\\[,;:! ]|~|\s)+(?=\d)/gu, "$1")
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
  if (found) {
    // «4A», «2C»: a number written against a letter is a coefficient (an equation being solved), not 4 amperes.
    const abuts = /^[a-zA-Zµ]/u.test(found[1]!) && found.index > 0 && /[\d)]/u.test(text[found.index - 1]!);
    if (abuts || !isUnit(found[1]!)) return null;
  }
  const unit = found ? found[1]!.replace(/\\(?:text|mathrm)\{([^{}]*)\}/gu, "$1").replace(/\s+/gu, "") : "";
  let number = (found ? text.slice(0, found.index) : text).trim();
  number = number.replace(/\^\{([^{}]*)\}/gu, "^($1)").replace(/[{}]/gu, "");
  if (!/\d/u.test(number) || !/^[\d.+\-*/^()\s]+$/u.test(number)) return null;
  const parsed = tryParseExpression(number);
  if (!parsed) return null;
  const value = evaluate(parsed, {});
  return Number.isFinite(value) ? { value, unit } : null;
}

/** How many decimals a written number has: «−0{,}001» has 3, «3» has none (the first number on the side). */
function decimals(side: string): number {
  const found = /\d(?:\{,\}|[.,])(\d+)/u.exec(side);
  return found ? found[1]!.length : 0;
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

/** «left ≟ right» when two sides are numbers that differ (rounding and a change of unit allowed), else null. */
function sumSlip(leftSide: string, rightSide: string): string | null {
  const left = numberOf(leftSide);
  if (!left) return null;
  for (const option of alternatives(rightSide)) {
    const right = numberOf(option);
    if (!right) continue;
    // Two units that differ and are both written: a conversion the app can't weigh.
    if (left.unit !== "" && right.unit !== "" && left.unit !== right.unit) continue;
    const scale = Math.max(Math.abs(left.value), Math.abs(right.value));
    // A value written to d decimals stands for anything within half its last digit («≈ −0,001», «≈ 3»).
    const rounding = 0.5 * 10 ** -decimals(option);
    if (scale === 0 || Math.abs(left.value - right.value) <= Math.max(tolerance * scale, rounding)) continue;
    if (
      left.value !== 0 &&
      right.value / left.value > 0 &&
      isUnitChange(right.value / left.value, left.unit + right.unit)
    )
      continue;
    return `${leftSide} ≟ ${option}`;
  }
  return null;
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
    // Matrices first: their rows are not lines («\\» parts both). Two matrices side by side are compared entry by entry.
    const { text, matrices } = MatrixBlocks.setAside(latex);
    const lines = text.replace(/\\(?:begin|end)\{[a-z*]+\}/gu, " ").split(/\\\\(?:\[[^\]]*\])?|\n|&/u);
    for (const line of lines) {
      const sides = line.split(relation).map((side) => side.trim());
      for (let index = 0; index + 1 < sides.length; index += 1) {
        const leftMatrix = MatrixBlocks.matrixOf(sides[index]!, matrices);
        const rightMatrix = MatrixBlocks.matrixOf(sides[index + 1]!, matrices);
        if (leftMatrix && rightMatrix) {
          const sameShape =
            leftMatrix.length === rightMatrix.length &&
            leftMatrix.every((row, at) => row.length === rightMatrix[at]!.length);
          if (!sameShape) continue;
          for (const [at, row] of leftMatrix.entries())
            for (const [column, entry] of row.entries()) {
              const slip = sumSlip(entry, rightMatrix[at]![column]!);
              if (slip) return slip;
            }
          continue;
        }
        const slip = sumSlip(sides[index]!, sides[index + 1]!);
        if (slip) return slip;
      }
    }
    return null;
  },
};
