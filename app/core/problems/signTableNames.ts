// A sign row named as its step names it. In MatA 2026 14 (the graph of f′), the table beside the steps called the
// row of f′'s signs «f(x)», false for f, while the step's own table, with the same signs, called it «f′(x)» (Mac report
// 2026-11-23, B23). A row whose signs a step's table writes under a name that differs only by its primes takes that
// name.

import type { SignTable } from "./signTable";

/** «+», «−», «0» of a row, nothing else. */
function signsOf(cells: readonly string[]): string {
  return cells
    .map((cell) =>
      cell
        .replace(/\\text\{([^{}]*)\}|\\mathrm\{([^{}]*)\}/gu, "$1$2")
        .replace(/[−–]/gu, "-")
        .replace(/[\s{}$]/gu, ""),
    )
    .filter((cell) => cell === "+" || cell === "-" || cell === "0")
    .join("");
}

/** A name in one spelling, primes as «'»: «f^{\prime}(x)», «f′(x)», «f'(x)». */
function spelled(name: string): string {
  return name
    .replace(/\\prime|′/gu, "'")
    .replace(/\^\{?('+)\}?/gu, "$1")
    .replace(/\\left|\\right|[\s$]/gu, "");
}

const unprimed = (name: string) => spelled(name).replace(/'/gu, "");

/** The rows of the tables a step writes in LaTeX («f'(x) & + & 0 & - \\ …»): each one's name and signs. */
function stepRows(latex: string): { name: string; signs: string }[] {
  const body = latex.replace(/\\(?:begin|end)\{array\}(?:\{[^{}]*\})?|\\hline/gu, " ");
  if (!body.includes("&")) return [];
  return body
    .split(/\\\\/u)
    .map((row) => row.split("&").map((cell) => cell.trim()))
    .filter((cells) => cells.length >= 3)
    .map((cells) => ({ name: spelled(cells[0]!), signs: signsOf(cells.slice(1)) }));
}

export function namedAsSteps(table: SignTable, stepLatex: readonly string[]): SignTable {
  const rows = stepLatex.flatMap(stepRows).filter((row) => row.signs.length >= 2);
  if (rows.length === 0) return table;
  let changed = false;
  const named = table.rows.map((row) => {
    const signs = signsOf(row.cells);
    if (signs.length < 2) return row;
    const own = spelled(row.name);
    const step = rows.find(
      (candidate) => candidate.signs === signs && candidate.name !== own && unprimed(candidate.name) === unprimed(own),
    );
    if (!step) return row;
    changed = true;
    return { ...row, name: step.name.replace(/'/gu, "′") };
  });
  return changed ? { ...table, rows: named } : table;
}
