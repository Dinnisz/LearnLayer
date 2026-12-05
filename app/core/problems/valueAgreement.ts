// A value the answer states against the one its own steps compute. A step worked out g(−1) = 4 − e⁴·0 − ½ − 1 = 5/2,
// and the answer and the graph's point said «g(−1) = 7/2», the value of f (Mac report 2026-11-23, C2): the sign was
// right, the student saw two values for one sum. Only a function at a number is compared («g(−1)», «f'(2)»), and only
// when both sides are plain numbers the app can work out.

import { MatrixBlocks } from "./matrixBlocks";
import { StepArithmetic } from "./stepArithmetic";

const relation = /\\approx|\\simeq|≈|=/u;
const tolerance = 0.01;

/** «g(-1)», «f'(2)», «h ( 1/2 )» in one spelling, or null when `side` isn't a function at a number. */
function pointKey(side: string): string | null {
  const text = side
    .replace(/\\left|\\right|\\,|\\ /gu, "")
    .replace(/−/gu, "-")
    .replace(/\\prime|′/gu, "'")
    .replace(/\^\{?'+\}?/gu, (primes) => primes.replace(/[^']/gu, ""))
    .replace(/\s+/gu, "");
  const match = /^([a-zA-Z])('*)\(([-+]?[\d.]+(?:\/\d+)?|[-+]?\\frac\{\d+\}\{\d+\})\)$/u.exec(text);
  if (!match) return null;
  const point = StepArithmetic.numberOf(match[3]!);
  if (!point || point.unit !== "") return null;
  return `${match[1]}${match[2]}(${+point.value.toFixed(9)})`;
}

const mathWords = new Set(["sin", "sen", "cos", "tan", "tg", "ln", "log", "exp", "sqrt", "lim"]);

/** A side with a word of a sentence in it («4 − e³ em x»), not only maths. */
function wordy(side: string): boolean {
  const plain = side.replace(/\\[A-Za-z]+/gu, " ");
  return (plain.match(/\p{L}{2,}/gu) ?? []).some((word) => !mathWords.has(word.toLowerCase()));
}

/**
 * The numbers each «g(a) = … = value» in `latex` (a card's formula, or a step's sentence) comes to, the last number of
 * the chain. An aligned chain («f(3) &= … \\ &= -\frac{9}{2}») is one line.
 */
function computed(latex: string): Map<string, number> {
  const found = new Map<string, number>();
  // A matrix's rows are not lines of the chain (`MatrixBlocks`).
  const lines = MatrixBlocks.setAside(latex)
    .text.replace(/\\(?:begin|end)\{[a-z*]+\}/gu, " ")
    .replace(/&/gu, " ")
    .replace(/\\\\(?:\[[^\]]*\])?(?=\s*(?:=|\\approx|≈))/gu, " ")
    .split(/\\\\(?:\[[^\]]*\])?|\n|,\s|;|\\quad/u);
  for (const line of lines) {
    // «… = \frac{5}{2} > 0»: the sign said after the value is not part of it.
    const plain = line.replace(/\s*(?:>|<|\\gt|\\lt|\\geq?|\\leq?|≥|≤)\s*0\s*\.?\s*$/u, "").replace(/\.\s*$/u, "");
    const sides = plain.split(relation).map((side) => side.trim());
    if (sides.length < 2) continue;
    // A sentence before the sum («Calculam-se os valores: g(-1)»): the function at its end.
    const head = /[a-zA-Z](?:'|′)*\s*\([^()]*\)$/u.exec(sides[0]!)?.[0] ?? sides[0]!;
    const key = pointKey(head);
    if (!key) continue;
    // The chain ends at the first side with words in it: «f(0) = 4 − e³ em x = 0» is not f(0) = 0.
    const words = sides.findIndex((side, index) => index > 0 && wordy(side));
    const chain = words < 0 ? sides : sides.slice(0, words);
    for (let index = chain.length - 1; index > 0; index -= 1) {
      const value = StepArithmetic.numberOf(chain[index]!);
      if (value && value.unit === "") {
        found.set(key, value.value);
        break;
      }
    }
  }
  return found;
}

/** The values stated in an answer's sentence or a figure's label: the maths between «$…$» and plain «g(−1) = 7/2». */
function stated(text: string): Map<string, number> {
  const found = new Map<string, number>();
  const pattern =
    /([a-zA-Z](?:'|′|\\prime|\^\{\\prime\})*\s*\\?(?:left)?\(\s*[-−+]?(?:[\d.,]+(?:\/\d+)?|\\frac\{\d+\}\{\d+\})\s*\\?(?:right)?\))\s*(?:=|\\approx|≈)\s*([-−+]?\s*(?:\\[dt]?frac\{\d+\}\{\d+\}|\d+(?:[.,]\d+)?(?:\s*\/\s*\d+)?))(?![\d.,]*(?:\s*[-+*/·×−\\^({]|[a-zA-Z]|\s*[a-zA-Z](?![a-zA-Z\s])))/gu;
  for (const match of text.replace(/\$/gu, " ").matchAll(pattern)) {
    const key = pointKey(match[1]!.replace(/(\d),(\d)/gu, "$1.$2"));
    const value = StepArithmetic.numberOf(match[2]!.replace(/\s+/gu, ""));
    if (key && value && value.unit === "") found.set(key, value.value);
  }
  return found;
}

export const ValueAgreement = {
  computed,
  stated,
  /**
   * The first value stated in `texts` (the answer, its LaTeX, the figure's labels) that the steps (`stepLatex`)
   * work out differently, as «g(-1): 3.5 ≠ 2.5»; null when every one they share agrees.
   */
  disagreement(stepLatex: readonly string[], texts: readonly string[]): string | null {
    const steps = new Map<string, number>();
    for (const latex of stepLatex) for (const [key, value] of computed(latex)) steps.set(key, value);
    if (steps.size === 0) return null;
    for (const text of texts) {
      for (const [key, value] of stated(text)) {
        const step = steps.get(key);
        if (step === undefined) continue;
        const scale = Math.max(Math.abs(step), Math.abs(value), 1e-9);
        if (Math.abs(step - value) > tolerance * scale) return `${key}: ${value} ≠ ${step}`;
      }
    }
    return null;
  },
};
