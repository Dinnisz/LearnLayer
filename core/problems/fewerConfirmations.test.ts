// MatA 2026 2.2 went to the stronger model on right answers, and showed the group's definition of f as its Answer while
// waiting (live test 2026-11-24, «outra vez isto de double check»). The fast model's real answers, cut to what matters.

import { describe, expect, it } from "vitest";
import { streamedPart } from "../ai/partialJSON";
import { Verifier } from "../math/verifier";
import { decodeProblemSolution } from "./problemSolution";
import { QuestionSessionRules } from "./questionSession";
import { realigned, signTableProblems, type SignTable } from "./signTable";

const points = [
  { text: "−∞", value: null },
  { text: "0", value: 0 },
  { text: "3", value: 3 },
];
const derivative = "x*(exp(3-x)-1)";

describe("a sign table on ]−∞, 3[", () => {
  it("takes «n.d.» at its end 3, which the study leaves out", () => {
    const table: SignTable = {
      variable: "x",
      points,
      rows: [{ name: "f'(x)", expression: derivative, cells: ["", "−", "0", "+", "n.d."] }],
      variation: { name: "f", expression: null, cells: ["", "↘", "4−e³", "↗", ""] },
    };
    expect(signTableProblems(table)).toEqual([]);
  });

  it("still finds «n.d.» inside, where the row's formula is defined", () => {
    const inside: SignTable = {
      variable: "x",
      points,
      rows: [{ name: "f'(x)", expression: derivative, cells: ["", "−", "n.d.", "+", ""] }],
      variation: null,
    };
    expect(signTableProblems(inside)).toEqual(["f'(x) at 0: 0, not undefined"]);
  });

  it("is realigned when it has no cell under −∞ and one past 3", () => {
    const shifted: SignTable = {
      variable: "x",
      points,
      rows: [
        { name: "x", expression: "x", cells: ["−", "0", "+", "+", "+"] },
        { name: "e^(3-x) − 1", expression: "exp(3-x) - 1", cells: ["+", "+", "+", "0", "−"] },
        { name: "f'(x)", expression: "x*(exp(3-x) - 1)", cells: ["−", "0", "+", "n.d.", "n.d."] },
      ],
      variation: { name: "f", expression: null, cells: ["↘", "4 − e³", "↗", "n.d.", ""] },
    };
    expect(signTableProblems(shifted).length).toBeGreaterThan(0);
    const fixed = realigned(shifted);
    expect(signTableProblems(fixed)).toEqual([]);
    expect(fixed.rows[2]!.cells).toEqual(["", "−", "0", "+", "n.d."]);
  });

  it("is not realigned when the signs are wrong either way", () => {
    const wrong: SignTable = {
      variable: "x",
      points,
      rows: [{ name: "f'(x)", expression: derivative, cells: ["+", "0", "−", "0", "+"] }],
      variation: null,
    };
    expect(realigned(wrong)).toBe(wrong);
  });
});

describe("a derivative check", () => {
  const f = "4 - exp(3-x)*(x+1) - 0.5*x^2";
  it("passes written the other way round", () => {
    expect(Verifier.outcome({ kind: "derivative", left: f, right: derivative, variable: "x" } as never)).toBe("passed");
    expect(Verifier.outcome({ kind: "derivative", left: derivative, right: f, variable: "x" } as never)).toBe("passed");
  });

  it("still fails when it is wrong both ways", () => {
    expect(Verifier.outcome({ kind: "derivative", left: f, right: "x*(exp(3-x)+1)", variable: "x" } as never)).toBe(
      "failed",
    );
  });
});

describe("the group's number in an answer for one of its items", () => {
  const labels = ["2", "2.1.", "2.2.", "2.3."];
  const definition = decodeProblemSolution({
    subject: "Matemática A",
    parts: [
      {
        label: "2",
        asks: "Considerar a definição por ramos da função f.",
        hint: "h",
        steps: [],
        answer: { text: "f(x) = …", expression: null },
      },
    ],
  });

  it("is never shown as the item's answer", () => {
    expect(QuestionSessionRules.part("2.2.", definition, labels, true)).toBeNull();
    expect(QuestionSessionRules.isGroupStem("2", "2.2.", labels)).toBe(true);
    // A group with one item, or a lone answer to the group itself, is still shown.
    expect(QuestionSessionRules.isGroupStem("2", "2.1.", ["2", "2.1."])).toBe(false);
    expect(QuestionSessionRules.part("2", definition, labels, true)?.label).toBe("2");
  });

  it("is not streamed as the item's answer, and «2.2» is the part for «2.2.»", () => {
    const stemOnly = JSON.stringify({ parts: [{ label: "2", answer: { text: "f(x) = …" } }] });
    expect(streamedPart(stemOnly, "2.2.")).toBeNull();
    const both = JSON.stringify({
      parts: [
        { label: "2", answer: { text: "f(x) = …" } },
        { label: "2.2", answer: { text: "decrescente em ]−∞, 0]" } },
      ],
    });
    expect(streamedPart(both, "2.2.")?.answerText).toBe("decrescente em ]−∞, 0]");
  });
});
