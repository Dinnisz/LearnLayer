// A written answer against its own variation table: «f é crescente em ]-∞, 2] … máximo em x = 2» beside a table that
// falls then rises (a minimum) is a contradiction the student must not be shown (live test 2026-11-23, MatA 2026 2.2:
// the steps and the table were right, the answer's sentence was not). Read from the arrows the app has checked.

import type { SignTable } from "./signTable";

type Way = "rises" | "falls";

/** The directions of the variation row, in order: ↗/↘ (or +/− in the derivative's row when there is no variation). */
function tableWays(table: SignTable): Way[] {
  const cells = table.variation?.cells ?? [];
  const ways: Way[] = [];
  for (const cell of cells) {
    if (/[↗⬈➚]/u.test(cell)) ways.push("rises");
    else if (/[↘⬊➘]/u.test(cell)) ways.push("falls");
  }
  if (ways.length > 0) return ways;
  const derivative = table.rows.find((row) => /['′]/u.test(row.name));
  for (const cell of derivative?.cells ?? []) {
    if (cell.trim() === "+") ways.push("rises");
    else if (/^[-−]$/u.test(cell.trim())) ways.push("falls");
  }
  return ways;
}

/** The directions an answer states, in the order it states them («decrescente … crescente»). */
function statedWays(answer: string): Way[] {
  const ways: Way[] = [];
  const pattern =
    /\b(decrescente|decreasing|crescente|increasing)\b|\b(mínimo|minimo|minimum)\b|\b(máximo|maximo|maximum)\b/giu;
  for (const match of answer.matchAll(pattern)) {
    const word = match[0].toLowerCase();
    if (word.startsWith("decresc") || word === "decreasing") ways.push("falls");
    else if (word.startsWith("cresc") || word === "increasing") ways.push("rises");
  }
  return ways;
}

/** The extremum an answer names: "min", "max", or null when it names none or both. */
function statedExtremum(answer: string): "min" | "max" | null {
  const minimum = /\b(mínimo|minimo|minimum)\b/iu.test(answer);
  const maximum = /\b(máximo|maximo|maximum)\b/iu.test(answer);
  if (minimum === maximum) return null;
  return minimum ? "min" : "max";
}

export const VariationAgreement = {
  /**
   * True when the answer's sentence says the opposite of its table: its first direction is not the table's first, or
   * it names a maximum where the table only turns from falling to rising (a minimum), or the reverse. Silent (false)
   * when either says too little to tell.
   */
  contradicts(answer: string, table: SignTable): boolean {
    const table_ = tableWays(table);
    const said = statedWays(answer);
    if (table_.length === 0) return false;
    if (said.length > 0 && said[0] !== table_[0]) return true;
    const extremum = statedExtremum(answer);
    if (extremum === null || table_.length < 2) return false;
    const turns = table_.slice(1).map((way, index) => `${table_[index]}>${way}`);
    const minimum = turns.includes("falls>rises");
    const maximum = turns.includes("rises>falls");
    if (extremum === "max" && minimum && !maximum) return true;
    if (extremum === "min" && maximum && !minimum) return true;
    return false;
  },
};
