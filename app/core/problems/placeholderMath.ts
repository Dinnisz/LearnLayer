// A «?» in a step's formula is a value the model left out, not maths: «\frac{6 - (-?)}{50}» (Mac report B, EO 3.2.9,
// a step whose numbers did not even give its own result). The stronger model writes the solution again.

import type { Part } from "./problemSolution";

/** `latex` without its \text{…} groups, where a «?» is a word's, not the maths'. */
function mathsOnly(latex: string): string {
  return latex.replace(/\\(?:text|textrm|textbf|textit|mathrm|mbox|operatorname)\s*\{[^{}]*\}/gu, "");
}

export const PlaceholderMath = {
  /** True when a formula has a «?» where a value should be. */
  inLatex(latex: string): boolean {
    return mathsOnly(latex).includes("?");
  },

  /** True when the part's answer or one of its step formulas has a «?» where a value should be. */
  inPart(part: Pick<Part, "answerLatex" | "cards">): boolean {
    return [part.answerLatex ?? "", ...(part.cards ?? []).map((card) => card.latex)].some(PlaceholderMath.inLatex);
  },
};
