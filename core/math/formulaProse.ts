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
  // «f' \text{ muda de sinal em } c \Rightarrow f(c) \text{ é extremo}»: a formula that is a sentence already, words
  // and maths together. Its last words finish it; split, «é extremo» hung under it on its own (round C of the Mac test).
  if (/\\(?:text|mbox|textrm|mathrm)\{[^{}]*\p{L}{2,}[^{}]*\s+\p{L}{2,}[^{}]*\}/u.test(math!))
    return { math: latex, prose: null };
  // Shown as plain text: «declive em x_0» is written out as «declive em x₀», not left with its underscore (report B).
  return { math: math!.trim().replace(/[,;]\s*$/, ""), prose: latexToUnicode(prose) };
}

/**
 * A formula made of words, with no fraction, power, index or root («\text{Crescimento Efetivo} = \text{Saldo Natural}
 * + \text{Saldo Migratório}»): set as a sentence that wraps, it never runs past its column (Mac report 2026-11-23, B15).
 */
export function isWordFormula(latex: string): boolean {
  if (/\\(?:frac|dfrac|tfrac|sqrt|int|sum|lim|begin)|[\^_]/u.test(latex)) return false;
  return (latexToUnicode(latex).match(/\p{L}{4,}/gu) ?? []).length >= 3;
}
