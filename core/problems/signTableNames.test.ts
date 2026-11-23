import { describe, expect, it } from "vitest";
import type { SignTable } from "./signTable";
import { namedAsSteps } from "./signTableNames";

const table: SignTable = {
  variable: "x",
  points: [{ text: "−∞" }, { text: "−1" }, { text: "0" }, { text: "3" }, { text: "+∞" }],
  rows: [{ name: "f(x)", cells: ["", "+", "0", "−", "0", "+", "0", "+", ""] }],
};

describe("a sign row's name", () => {
  it("is the one its step gives the same signs (Mac report 2026-11-23, B23)", () => {
    const step = String.raw`\begin{array}{c|ccccccc} x & -\infty & & -1 & & 0 & & 3 & & +\infty \\ \hline f'(x) & & + & 0 & - & 0 & + & 0 & + & \end{array}`;
    expect(namedAsSteps(table, [step]).rows[0]!.name).toBe("f′(x)");
  });

  it("stays when the step's signs or its letter differ", () => {
    const other = String.raw`\begin{array}{c|c} x & 0 \\ \hline f'(x) & - & 0 & + \end{array}`;
    expect(namedAsSteps(table, [other])).toBe(table);
    const letter = String.raw`\begin{array}{c|c} g'(x) & + & 0 & - & 0 & + & 0 & + \end{array}`;
    expect(namedAsSteps(table, [letter])).toBe(table);
    expect(namedAsSteps(table, ["f'(x) = 3x^2"])).toBe(table);
  });
});
