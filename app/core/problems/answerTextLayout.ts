// Port of LearnLayer/Math/AnswerLines.swift and LearnLayer/Problems/AnswerTextLayout.swift @ ref 2026-11-04. A long
// answer is one formula, and a narrow stage scales it until it is barely larger than the question: clauses on their own
// lines each fit at the size they were asked for. Each line is then words written out (a part answered in words, "(i)
// Não") or a LaTeX line typeset.

import { isProsePlain, latexToUnicode, undoubledCommands } from "../math/latexText";
import { NoteMath } from "../math/noteMath";

const trimSpaces = (text: string) => text.replace(/^[ \t]+|[ \t]+$/gu, "");
const isLetter = (ch: string | undefined) => ch !== undefined && /^\p{L}$/u.test(ch);

export const AnswerLines = {
  /** The answer's clauses, one per line: split at a top-level `;`, at `\quad \text{(ii) …}`, and at a comma followed by
   * LaTeX spacing. The whole answer when it has one clause. */
  clauses(latex: string): string[] {
    const parts: string[] = [];
    let current = "";
    let depth = 0;
    let index = 0;
    const close = () => {
      const piece = trimSpaces(current);
      if (piece !== "") parts.push(piece);
      current = "";
    };
    while (index < latex.length) {
      const character = latex[index]!;
      if (character === "{") {
        depth += 1;
        current += character;
        index += 1;
        continue;
      }
      if (character === "}") {
        depth = Math.max(0, depth - 1);
        current += character;
        index += 1;
        continue;
      }
      if (depth === 0 && character === ";" && !isSpacingCommand(latex, index)) {
        // A semicolon at the top level ends a clause ("[0,3]; \min"). «\;» is a space: «= 15000\;\Rightarrow\; j ≈ …»
        // was cut into «…\», «⇒\» and «j ≈ …», the arrow alone on a line (MatA 2026 12, live test 2026-11-24).
        close();
        index = skipSpacing(latex, index + 1);
        continue;
      }
      if (depth === 0 && character === "\\") {
        const next = partBreak(latex, index);
        if (next !== null) {
          // `\quad \text{(ii) …}`: the next part starts on its own line.
          close();
          index = next;
          continue;
        }
      }
      if (depth === 0 && character === "," && isClauseBreak(latex, index)) {
        close();
        index = skipSpacing(latex, index + 1);
        continue;
      }
      current += character;
      index += 1;
    }
    close();
    // A clause that is only an arrow («\Rightarrow» on a line of its own, MatA 2026 12 live) leads the next one: «⇒» was
    // left alone on a line of the answer.
    const joined: string[] = [];
    for (let at = 0; at < parts.length; at += 1) {
      const part = parts[at]!;
      if (
        /^(?:\\(?:Rightarrow|implies|Longrightarrow|therefore|Leftrightarrow|iff)|⇒|∴)$/u.test(part) &&
        at + 1 < parts.length
      ) {
        parts[at + 1] = `${part} ${parts[at + 1]}`;
        continue;
      }
      joined.push(part);
    }
    return joined.length > 1 ? joined : [latex];
  },
};

/** The `;` at `mark` is LaTeX's medium space `\;`: an odd run of backslashes right before it (`\\;` is a line break
 * then a semicolon). */
function isSpacingCommand(latex: string, mark: number): boolean {
  let slashes = 0;
  for (let index = mark - 1; index >= 0 && latex[index] === "\\"; index -= 1) slashes += 1;
  return slashes % 2 === 1;
}

/** A comma starts a new clause when LaTeX spacing follows it (`,\ \text`). A comma inside a number or an interval does
 * not. */
function isClauseBreak(latex: string, mark: number): boolean {
  let index = mark + 1;
  while (index < latex.length && latex[index] === " ") index += 1;
  if (index >= latex.length || latex[index] !== "\\") return false;
  const character = latex[index + 1];
  if (character === undefined) return true;
  return character === " " || character === "\\" || character === "," || character === ";";
}

/** A `\quad` or `\qquad` followed by a part label in words (`\quad \text{(iii) …`) ends a clause. Where the label
 * starts. */
function partBreak(latex: string, mark: number): number | null {
  const match = /^\\q?quad(?![A-Za-z])\s*(?=\\text\{\s*\([a-z]{1,4}\))/iu.exec(latex.slice(mark));
  return match ? mark + match[0].length : null;
}

function skipSpacing(latex: string, start: number): number {
  let index = start;
  while (index < latex.length) {
    if (latex[index] === " ") {
      index += 1;
      continue;
    }
    if (latex[index] === "\\") {
      const next = index + 1;
      if (next < latex.length && isLetter(latex[next])) break;
      index = next < latex.length ? next + 1 : next;
      continue;
    }
    break;
  }
  return index;
}

/** A line of the answer: words written out, or a LaTeX line typeset. */
export type AnswerPiece = { kind: "prose"; line: string } | { kind: "latex"; line: string };

/**
 * A piece that is only an arrow («\;\Rightarrow\;») leads the piece after it: «⇒» stood alone on a line of the
 * answer (live test 2026-11-24, MatA 12).
 */
export function joinArrows(pieces: AnswerPiece[]): AnswerPiece[] {
  const arrow =
    /^(?:\\[,;: ]|\\q?quad|\s)*(?:\\(?:Rightarrow|implies|Longrightarrow|therefore|Leftrightarrow|iff)|⇒|∴)(?:\\[,;: ]|\\q?quad|\s)*$/u;
  const joined: AnswerPiece[] = [];
  for (let at = 0; at < pieces.length; at += 1) {
    const piece = pieces[at]!;
    const next = pieces[at + 1];
    if (next && next.kind === "latex" && arrow.test(piece.line)) {
      pieces[at + 1] = { kind: "latex", line: `${piece.line.trim()} ${next.line}` };
      continue;
    }
    joined.push(piece);
  }
  return joined;
}

const prose = (line: string): AnswerPiece => ({ kind: "prose", line });
const latexPiece = (line: string): AnswerPiece => ({ kind: "latex", line });

/**
 * An answer's line with words in it: set in the text's font, its maths composed where it stands. «decrescente em
 * ]−∞, 0]» came out whole in the maths' italic, beside a line set upright (review of 2026-11-23, B4).
 */
export function answerLineHasWords(line: string): boolean {
  if (AnswerTextLayout.isProseLine(line)) return true;
  return NoteMath.pieces(line).some((piece) => !piece.isMath && /\p{L}{3,}/u.test(piece.text));
}

export const AnswerTextLayout = {
  /** Breaks one answer string into display pieces. Splits on `;`, on part labels such as `(a)`, and before
   * implication arrows (`⇒`, `=>`, `→`). */
  pieces(text: string): AnswerPiece[] {
    return joinArrows(AnswerTextLayout.rawPieces(text));
  },

  rawPieces(text: string): AnswerPiece[] {
    const trimmed = text.trim();
    if (trimmed === "") return [];
    // «(x-3)^2+y^2+z^2=45», an answer the model wrote as LaTeX with no command in it, is maths too: it was shown with
    // its carets (Mac report B, MatA 2026 4.2).
    if (trimmed.includes("\\") || trimmed.includes("^{") || trimmed.includes("_") || /\^[0-9A-Za-z]/u.test(trimmed)) {
      // Each `\\` row on its own line; a row of words with only plain maths between them is written out, the rest
      // stays typeset.
      return latexRows(undoubledCommands(trimmed)).flatMap((row) => {
        if (AnswerTextLayout.isWordsRow(row)) {
          const words = tidiedWords(latexToUnicode(row));
          return words === "" ? [] : [prose(words)];
        }
        return splitLatex(row).map(latexPiece);
      });
    }
    // «x + 3y - 33 = 0», a plain answer that is only a formula, is typeset: written out it kept its hyphen and the text's
    // italic (Mac report B, MatA 2026 4.1).
    if (isPlainFormula(trimmed)) return [latexPiece(trimmed.replace(/−/gu, "-"))];
    return splitProse(trimmed).map(prose);
  },

  /** Words in \text{…} and nothing outside them that Unicode can't write faithfully: no scripts, fractions, roots or
   * limits ("0 \text{ e } +\infty"). */
  isWordsRow(latex: string): boolean {
    const textGroup = /\\(?:text|textbf|textit|mathrm)\{[^{}]*\}/gu;
    if (!textGroup.test(latex)) return false;
    const rest = latex
      .replace(textGroup, "")
      .replace(
        /\\(?:infty|pi|to|cdot|times|le|leq|ge|geq|neq|ne|approx|pm|in|notin|quad|qquad|alpha|beta|theta|lambda|mu|sigma|Rightarrow|Leftrightarrow)(?![A-Za-z])|\\[ ,;:!]/gu,
        "",
      );
    return !/[\\^_{}]/u.test(rest);
  },

  /** Lines set in the body font rather than the maths italic: long prose, or a part answered in words ("(i) Não",
   * "(iv) 0 e e"). */
  isProseLine(line: string): boolean {
    return isProsePlain(line) || /^\([a-z]{1,4}\)\s/iu.test(line) || hasSentenceWords(line);
  },
};

/**
 * A plain line that is one formula: a relation between letters, digits and operators, with no word but a function's
 * name, and no part label («(B)»).
 */
function isPlainFormula(line: string): boolean {
  if (!/^[A-Za-z0-9\s+\-−*/=<>().,]+$/u.test(line) || !/[=<>]/u.test(line)) return false;
  if (/^\(?[A-Za-z]\)/u.test(line)) return false;
  const words = line.match(/[A-Za-z]{2,}/gu) ?? [];
  return words.every((word) => functionWords.test(word));
}

/** Names of functions, never words of a sentence. */
const functionWords =
  /^(?:arcsen|arcsin|arccos|arctan|arctg|senh|sinh|cosh|tanh|cotg|sech|csch|sen|sin|cos|tan|cot|sec|csc|log|lim|exp|max|min|sup|inf|det|mod)$/iu;

/**
 * A short sentence with maths in it: three words of four letters or more, or four of three («I é falsa: f′ só muda de
 * sinal em x = −1», «The function is not continuous at x = 3»). Shown as a sentence, not in the maths' italic (Mac
 * report B).
 */
function hasSentenceWords(line: string): boolean {
  const words = (line.match(/\p{L}{3,}/gu) ?? []).filter((word) => !functionWords.test(word));
  return words.filter((word) => [...word].length >= 4).length >= 3 || words.length >= 4;
}

/** Rows split at top-level `\\`, except inside an environment (a table or cases keep their rows together). */
function latexRows(latex: string): string[] {
  if (latex.includes("\\begin")) return [latex];
  return latex
    .split("\\\\")
    .map((row) => row.trim())
    .filter((row) => row !== "");
}

/** A written-out row reads as a sentence: "x = −1", and no clause mark left at the end ("(i) Não;"). */
function tidiedWords(words: string): string {
  return trimSpaces(words.replace(/\s*(?<![<>!=])=(?!=)\s*/gu, " = ").replace(/[;,]\s*$/u, ""));
}

/** A formula of logic: there «⇒» is one of its symbols, not the step from one line to the next. */
const logicFormula = /[∧∨¬∴∀∃⊢]|\\(?:land|lor|neg|lnot|wedge|vee|therefore|forall|exists|vdash)(?![A-Za-z])/u;

// «→» is never a break: it is an implication («P → Q»), a reaction («2 H₂ + O₂ → 2 H₂O») or a limit («x → 0»), and a
// line cut there lost the arrow (Filosofia 714, question 3, live test 2026-12-30).
function splitProse(text: string): string[] {
  let chunks = [text];
  for (const separator of logicFormula.test(text) ? [";"] : [";", " ⇒ ", " => "])
    chunks = chunks.flatMap((chunk) => chunk.split(separator));
  chunks = chunks.flatMap(splitPartLabels);
  return chunks.map((chunk) => chunk.trim()).filter((chunk) => chunk !== "");
}

function splitPartLabels(text: string): string[] {
  const parts: string[] = [];
  let start = 0;
  for (const match of text.matchAll(/(?<=\)|\])\s*(?=\([a-z]\))/giu)) {
    if (match.index > start) parts.push(text.slice(start, match.index));
    start = match.index;
  }
  if (start < text.length) parts.push(text.slice(start));
  return parts.length === 0 ? [text] : parts;
}

function splitLatex(text: string): string[] {
  let lines = [text];
  const breaks = logicFormula.test(text) ? [";"] : [";", " \\Rightarrow ", " \\Rightarrow", " \\implies "];
  for (const separator of breaks) {
    lines = lines.flatMap((line) => topLevelComponents(line, separator));
  }
  return lines.map((line) => line.trim()).filter((line) => line !== "");
}

/** Splits only outside braces, so `\text{(i) Não;}` stays one group. */
function topLevelComponents(text: string, separator: string): string[] {
  const parts: string[] = [];
  let current = "";
  let depth = 0;
  let index = 0;
  while (index < text.length) {
    // «\;» is a space, not a «;» between clauses: split there, «15000\;\Rightarrow\; j» left «⇒» on a line of its own.
    if (depth === 0 && text.startsWith(separator, index) && !(separator === ";" && text[index - 1] === "\\")) {
      parts.push(current);
      current = "";
      index += separator.length;
      continue;
    }
    const character = text[index]!;
    if (character === "{") depth += 1;
    if (character === "}") depth = Math.max(0, depth - 1);
    current += character;
    index += 1;
  }
  parts.push(current);
  return parts.filter((part) => part !== "");
}
