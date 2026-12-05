// An answer with more than one value: «θ = π/6 ou θ = 5π/6», «x = -1, x = 2», «S = {1, 3}». The expected answer
// (`answer.expression`) lists them as «pi/6, 5*pi/6»; a list never read as one expression, so «Let me try» answered
// nothing at all (Mac report 2026-11-23, A5). Here both sides are split into their values and compared as sets.

import { tryParseExpression, type Expression } from "../math/expression";

/** Splits `text` at commas and semicolons outside brackets. */
function topLevel(text: string, separator: (text: string, at: number) => boolean): string[] {
  const pieces: string[] = [];
  let depth = 0;
  let start = 0;
  for (let at = 0; at < text.length; at++) {
    const char = text[at]!;
    if (char === "(" || char === "[") depth += 1;
    else if (char === ")" || char === "]") depth = Math.max(0, depth - 1);
    else if (depth === 0 && separator(text, at)) {
      pieces.push(text.slice(start, at));
      start = at + 1;
    }
  }
  pieces.push(text.slice(start));
  return pieces.map((piece) => piece.trim()).filter((piece) => piece !== "");
}

const words = /\s+(?:ou|or|e|and)\s+/giu;

/** The values of the expected answer, ASCII as the model writes it («pi/6, 5*pi/6»); one value for a plain answer. */
export function expectedItems(expression: string): string[] {
  const text = expression.replace(/[{}]/g, " ").replace(words, ";");
  return topLevel(text, (line, at) => line[at] === "," || line[at] === ";");
}

/**
 * The values a student typed. A comma between two digits is a decimal comma («0,5»), unless that reading gives fewer
 * values than `count` and a plain split gives exactly `count` («pi/6,5pi/6»).
 */
export function typedItems(typed: string, count: number): string[] {
  const text = typed
    .replace(/^\s*[A-Za-zθα-ω]\s*=\s*(?=\{)/u, "")
    .replace(/[{}]/g, " ")
    .replace(words, ";");
  const decimal = topLevel(text, (line, at) => {
    if (line[at] === ";") return true;
    if (line[at] !== ",") return false;
    return !(/\d/.test(line[at - 1] ?? "") && /\d/.test(line[at + 1] ?? ""));
  });
  if (decimal.length >= count) return decimal;
  const plain = topLevel(text, (line, at) => line[at] === "," || line[at] === ";");
  return plain.length === count ? plain : decimal;
}

/** The expected answer's values as expressions, or null when one of them can't be read. */
export function expectedValues(expression: string | null | undefined): Expression[] | null {
  if (!expression) return null;
  const items = expectedItems(expression);
  if (items.length === 0) return null;
  const parsed = items.map((item) => tryParseExpression(item));
  return parsed.every((value) => value !== null) ? (parsed as Expression[]) : null;
}

/** «30°», «150 º», «30 graus»: the number of degrees, written so the value can be read in radians; null otherwise. */
export function inRadians(item: string): string | null {
  const match = /^(.*?\d[\d.,]*)\s*(?:°|º|graus|degrees|deg)$/iu.exec(item.trim());
  return match ? `(${match[1]!.replace(",", ".")})*pi/180` : null;
}

export type ListOutcome = "matches" | "partial" | "differs";

/**
 * How the typed values compare with the expected ones, order aside: all of them and nothing else matches; some of
 * them and nothing wrong is partial («Tens uma das duas»); anything else differs.
 */
export function compareLists<T>(given: T[], expected: T[], agree: (given: T, expected: T) => boolean): ListOutcome {
  const left = [...expected];
  for (const value of given) {
    const found = left.findIndex((candidate) => agree(value, candidate));
    if (found < 0) return "differs";
    left.splice(found, 1);
  }
  return left.length === 0 ? "matches" : "partial";
}
