// The answer's value put back into the equation its own steps set up. MatA 2026 12 was answered «j ≈ 1,439 %» over the
// step «500(1 + 100/j)((1 + j/100)²⁵ − 1) = 15 000», whose root is 1,375: no check came with it, and it was shown as
// confirmed (live test 2026-11-25). A value rounded to its last digit solves the equation when the equation changes
// sign within half that digit of it.

import { evaluate, variables, type Expression } from "../math/expression";
import type { Part } from "./problemSolution";
import { MatrixBlocks } from "./matrixBlocks";
import { StepAlgebra } from "./stepAlgebra";
import { StepArithmetic } from "./stepArithmetic";

/** The answer's single number and the half of its last digit: «1.439» → 1.439 ± 0.0005. */
function answerValue(expression: string | null | undefined): { value: number; half: number } | null {
  const text = (expression ?? "").trim().replace(",", ".");
  const match = /^[-−]?\d+(?:\.(\d+))?$/u.exec(text);
  if (!match) return null;
  const value = Number(text.replace("−", "-"));
  if (!Number.isFinite(value)) return null;
  return { value, half: 0.5 * 10 ** -(match[1]?.length ?? 0) };
}

/**
 * The variable the answer gives its value to («j ≈ 1,439 %» in its text or its last step), or null. A variable given
 * another number is not it: «o máximo é 5, em x = 2» answers 5, and x = 2 is where it happens (live test 2026-12-24:
 * a right solution by derivatives was refused because 5 does not solve «−4x + 8 = 0»).
 */
function answerVariable(part: Part, answer: { value: number; half: number }): string | null {
  const cards = part.cards ?? [];
  const sources = [part.answer.text, cards[cards.length - 1]?.latex ?? ""];
  for (const source of sources) {
    const given =
      /(?<![A-Za-z\\])([A-Za-z])(?:_\{?\w+\}?)?\s*(?:=|≈|\\approx)\s*([-−]?\d+(?:(?:[.,]|\{,\})\d+)?)(\s*(?:[/^*+·×÷√]|\\(?:c?dot|times|sqrt|frac|pi)|[-−]\s*\d|[A-Za-z(]))?/gu;
    for (const match of source.matchAll(given)) {
      // The start of a calculation («x = 2√3»): its value isn't read here, so it may be the answer's.
      if (match[3] !== undefined) return match[1]!;
      const digits = match[2]!.replace("{,}", ".").replace(",", ".").replace("−", "-");
      const half = 0.5 * 10 ** -(digits.split(".")[1]?.length ?? 0);
      const value = Number(digits);
      const same = [1, 0.01, 100].some(
        (factor) => Math.abs(value - answer.value * factor) <= Math.max(half, answer.half * factor) + 1e-12,
      );
      if (same) return match[1]!;
    }
  }
  return null;
}

/** The equations a part's steps write in the one variable `name`: «expression = number». */
function equations(part: Part, name: string): { line: string; side: Expression; target: number }[] {
  const found: { line: string; side: Expression; target: number }[] = [];
  for (const card of part.cards ?? []) {
    // A matrix's rows are not equations (`MatrixBlocks`).
    const lines = MatrixBlocks.setAside(card.latex ?? "")
      .text.replace(/\\(?:begin|end)\{[a-z*]+\}/gu, " ")
      .split(/\\\\(?:\[[^\]]*\])?|\n|&|\\quad|\\qquad|\\(?:Rightarrow|implies|iff|Leftrightarrow)\b/u);
    for (const line of lines) {
      const sides = line.split("=");
      if (sides.length !== 2) continue;
      for (const [variableSide, numberSide] of [
        [sides[0]!, sides[1]!],
        [sides[1]!, sides[0]!],
      ] as const) {
        const side = StepAlgebra.expression(variableSide);
        const target = StepArithmetic.value(numberSide);
        if (!side || target === null) continue;
        const names = variables(side);
        if (names.size !== 1 || !names.has(name)) continue;
        found.push({ line: line.trim(), side, target });
      }
    }
  }
  return found;
}

export const EquationRoot = {
  /**
   * The equation the answer's value does not solve, as «equation at value», or null: none to test, or every one holds
   * within the answer's rounding. A value in percent is also tried as a fraction, and the other way round.
   */
  slip(part: Part): string | null {
    const answer = answerValue(part.answer.expression);
    const name = answer && answerVariable(part, answer);
    if (!answer || !name) return null;
    for (const { line, side, target } of equations(part, name)) {
      const f = (x: number) => evaluate(side, { [name]: x }) - target;
      const solves = (value: number, half: number) => {
        const low = f(value - half);
        const high = f(value + half);
        if (!Number.isFinite(low) || !Number.isFinite(high)) return true;
        const scale = Math.max(1, Math.abs(target));
        return low * high <= 0 || Math.min(Math.abs(low), Math.abs(high)) <= 1e-9 * scale;
      };
      const holds = [1, 0.01, 100].some((factor) => solves(answer.value * factor, answer.half * factor));
      if (!holds) return `${line} at ${name} = ${answer.value}`;
    }
    return null;
  },
};
