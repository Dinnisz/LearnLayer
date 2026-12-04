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

/**
 * A «formula» that is mostly words in `\text{…}` («\text{Adicionou-se … a } 3{,}0\,\text{dm}^3 \text{ de …}»),
 * written back as a sentence with its maths between `$…$`, so it reads in the text's font: the FQA 2026 5.1 statement
 * came out in KaTeX's small serif, beside questions set in sans (Mac report 2026-11-23, B12). Null when the maths
 * outweighs the words.
 */
export function proseFromTextHeavyLatex(latex: string, share = 1.5, fewest = 20): string | null {
  const pieces: { text: boolean; value: string }[] = [];
  let at = 0;
  for (const match of latex.matchAll(/\\(?:text|textrm|mbox)\{([^{}]*)\}/gu)) {
    if (match.index > at) pieces.push({ text: false, value: latex.slice(at, match.index) });
    pieces.push({ text: true, value: match[1]! });
    at = match.index + match[0].length;
  }
  if (at < latex.length) pieces.push({ text: false, value: latex.slice(at) });
  const length = (text: boolean) =>
    pieces.filter((piece) => piece.text === text).reduce((sum, piece) => sum + piece.value.trim().length, 0);
  const words = length(true);
  if (words < fewest || words < length(false) * share) return null;
  return pieces
    .map((piece) => {
      if (piece.text) return piece.value;
      const space = /^(?:\s|\\[,;: ]|~)+$/u;
      const lead = /^(?:\s|\\[,;: ]|~)+/u.exec(piece.value)?.[0] ?? "";
      const trail = /(?:\s|\\[,;: ]|~)+$/u.exec(piece.value)?.[0] ?? "";
      if (space.test(piece.value) || piece.value === "") return piece.value === "" ? "" : " ";
      const math = piece.value.slice(lead.length, piece.value.length - trail.length);
      return `${lead ? " " : ""}$${math}$${trail ? " " : ""}`;
    })
    .join("")
    .replace(/\s{2,}/gu, " ")
    .trim();
}
