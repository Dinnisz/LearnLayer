// The algebra a step writes out, done again by the app: in a chain «a = b = c», two sides next to each other that both
// hold a variable must be the same expression. The ODE test's step wrote «−λ·[−λ(1−λ)] = −λ²(1−λ)», a sign lost
// (live test 2026-11-24); `StepArithmetic` only redoes sums of numbers, and let it through.
// Left out, so a right step is never taken for a wrong one: a side that is only a number (an equation being solved,
// «… = 0»), a function's name with its argument («f(x) = …»), and what the reader can't evaluate (determinants,
// matrices, limits, integrals, sums).
// Also left out (2026-11-24, 29 of 163 saved answers flagged, all of them right): sides with different letters, a
// value put in for a name a step defined elsewhere («500 r … = 500 (1 + j/100) …», «π R² = π x²»); a side next to an
// approximation («≈») or an inequality, which are not equalities; angles in degrees; and \bigl( … \bigr), read as
// the brackets they are.

import { evaluate, tryParseExpression, variables, type Expression } from "../math/expression";
import { latexExpression } from "../illustrations/latexIntegral";

const relation = /=/u;
/** Not equalities: an approximation or an inequality parts a chain, as logic between equations does. */
const notEqual =
  /\\(?:to|mapsto|rightarrow|longrightarrow|approx|simeq|sim|neq|ne|leq?|geq?|leqslant|geqslant|ll|gg|lt|gt)(?![a-zA-Z])|[≈≃≠≤≥<>]/u;
const unreadable =
  /\\(?:det|begin|end|lim|int|sum|prod|vec|overrightarrow|mathbf|text|operatorname|binom|pmatrix|inf|sup|min|max|arg|circ|overline|bar|oplus|otimes|infty)(?![a-zA-Z])|\\\\|&|\||°/u;
/** \bigl( … \bigr), \Big[ … \Big]: sizes of brackets, nothing to compute. */
const bracketSize = /\\(?:[bB]igg?[lrm]?)(?![a-zA-Z])/gu;
const functions = new Set(["sin", "cos", "tan", "ln", "log", "exp", "sqrt", "abs", "asin", "acos", "atan"]);

/** A side as an expression, or null when it can't be read or isn't worth comparing. */
function sideExpression(side: string): Expression | null {
  const text = side.trim();
  if (text === "" || unreadable.test(text)) return null;
  // «\cos 2t»: a function without brackets round its argument, read as cos(2)·t; only «\cos(2t)» is compared.
  if (
    /\\(?:sin|cos|tan|cot|sec|csc|ln|log|exp|arcsin|arccos|arctan)(?:\^\{?[^{}\s]*\}?)?\s*(?![\s(]|\\left|\\bigl?\(|\\Bigl?\()/u.test(
      text,
    )
  )
    return null;
  // A name alone («\lambda_1», «x»): a value given, as in «\lambda_1 = \lambda_2 = 0», not an expression to compare.
  if (/^\\?[A-Za-z]+(?:_\{?[A-Za-z0-9]+\}?)?$/u.test(text)) return null;
  // «f(x)», «g'(1)»: a function's name, not a product.
  if (/^[a-zA-Z](?:'|′|\\prime)*\s*(?:\\left)?\(/u.test(text)) return null;
  let ascii = latexExpression(
    text
      .replace(/\\left|\\right/gu, "")
      .replace(bracketSize, "")
      .replace(/\\(?:cdot|times)/gu, "*")
      .replace(/\\[,;:! ]/gu, " ")
      .replace(/−/gu, "-"),
  );
  // Greek letters are names; a name right before «(» is a product, unless it is a function.
  ascii = ascii.replace(/\b([A-Za-z]+)\s*\(/gu, (whole, name: string) => (functions.has(name) ? whole : `${name}*(`));
  ascii = ascii.replace(/\)\s*\(/gu, ")*(").replace(/(\d)\s*([A-Za-z(])/gu, "$1*$2");
  const parsed = tryParseExpression(ascii);
  // No letter, or «i»: the imaginary unit («i^{37} = i») has no real value to put in.
  if (!parsed || variables(parsed).size === 0 || variables(parsed).has("i")) return null;
  return parsed;
}

/** Whether `a` and `b` take the same values: compared at a few points where both are defined. */
function same(a: Expression, b: Expression): boolean | null {
  const left = variables(a);
  const right = variables(b);
  // Other letters on one side: a value put in for a name (`r = 1 + j/100` in an earlier step), not a slip to find.
  if (left.size !== right.size || [...left].some((name) => !right.has(name))) return null;
  const names = [...left];
  if (names.length > 3) return null;
  let compared = 0;
  for (let attempt = 0; attempt < 12 && compared < 5; attempt += 1) {
    const values: Record<string, number> = {};
    for (const [index, name] of names.entries()) values[name] = 0.37 + (0.61 * ((attempt * 7 + index * 3) % 11)) / 11;
    const left = evaluate(a, values);
    const right = evaluate(b, values);
    if (!Number.isFinite(left) || !Number.isFinite(right)) continue;
    compared += 1;
    const scale = Math.max(1, Math.abs(left), Math.abs(right));
    if (Math.abs(left - right) > 1e-6 * scale) return false;
  }
  return compared >= 3 ? true : null;
}

export const StepAlgebra = {
  /** The first pair of sides in `latex` that are not the same expression, as «left ≟ right»; null when none. */
  slip(latex: string | null | undefined): string | null {
    if (!latex) return null;
    const lines = latex
      .replace(/\\(?:begin|end)\{(?:aligned|align\*?|gathered|split)\}/gu, " ")
      .replace(/&/gu, " ")
      .replace(/\\\\(?:\[[^\]]*\])?(?=\s*(?:=|\\approx))/gu, " ")
      // Logic between equations («x = 0 \vee e^{3-x} = 1 \iff x = 3») parts them: each is its own equation.
      .split(
        /\\\\(?:\[[^\]]*\])?|\n|\\quad|\\qquad|;|,\s|\\(?:iff|Leftrightarrow|Rightarrow|implies|vee|wedge|lor|land|therefore)\b|\\text\{[^{}]*\}/u,
      );
    for (const line of lines) {
      if (/\\begin\{/u.test(line)) continue;
      for (const sides of line.split(notEqual).map((piece) => piece.split(relation))) {
        // A lone «a = b» is an equation being solved; only a chain «a = b = c» writes the same thing twice.
        if (sides.length < 3) continue;
        for (let index = 0; index + 1 < sides.length; index += 1) {
          const left = sideExpression(sides[index]!);
          const right = sideExpression(sides[index + 1]!);
          if (!left || !right) continue;
          if (same(left, right) === false) return `${sides[index]!.trim()} ≟ ${sides[index + 1]!.trim()}`;
        }
      }
    }
    return null;
  },
};
