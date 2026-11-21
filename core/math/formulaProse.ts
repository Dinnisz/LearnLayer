// A formula the model wrote with a sentence at its end («f(c) = d \quad \text{pelo Teorema de Bolzano-Cauchy}»):
// the sentence is words, not maths. In the Formulas column it was set in KaTeX's serif text font, as wide as the
// formula, and ran to the screen's edge (live test 2026-11-21). Split off, it is shown under the formula as a caption.

import { latexToUnicode } from "./latexText";

const sentenceAtEnd =
  /^(.*?)(?:\s*(?:\\[,;:!]|\\q?quad|~|\\ )\s*)*\\(?:text|mbox|textrm|mathrm)\{([^{}]+)\}\s*\.?\s*$/s;

const endsInRelation =
  /(?:\\(?:Rightarrow|Leftarrow|Leftrightarrow|implies|iff|to|rightarrow|longrightarrow|Longrightarrow|therefore|because|le|ge|leq|geq|ne|neq|approx|equiv|in)|[=<>⇒⇔→≤≥≠∈])\s*$/;

/** The formula and the trailing sentence (two words or more), or the formula alone when it ends in maths. */
export function trailingProse(latex: string): { math: string; prose: string | null } {
  const match = sentenceAtEnd.exec(latex);
  if (!match) return { math: latex, prose: null };
  const [, math, words] = match;
  const prose = words!.trim();
  if (math!.trim() === "" || prose.split(/\s+/).length < 2) return { math: latex, prose: null };
  // «f'' > 0 \Rightarrow \text{concavidade para cima}»: the sentence finishes the formula; split, it left «f'' > 0 ⇒».
  if (endsInRelation.test(math!.replace(/[,;]?\s*$/, ""))) return { math: latex, prose: null };
  // Shown as plain text: «declive em x_0» is written out as «declive em x₀», not left with its underscore (report B).
  return { math: math!.trim().replace(/[,;]\s*$/, ""), prose: latexToUnicode(prose) };
}
