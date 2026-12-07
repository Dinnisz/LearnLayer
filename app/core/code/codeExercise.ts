// 2026-12-07: a programming exercise with the program as the protagonist (Dinis, «See it explain · Code»: the Java quiz
// showed «double ¬ → String» in the maths' serif, the fix as running text, and the program small in the corner). The app
// finds the program in the statement, the lines the answer is about and the fix the answer gives for them, and turns a
// step's text-only LaTeX («\text{String label = String.valueOf(avg);}») into words and code, never into a formula.

import { CodeLanguages, codeTokens, type CodeLanguage } from "./codeTokenizer";
import { CodeText, isCodeLike, isStrongCode } from "./codeText";

/** One line of the program as printed: its number (the printed one, or its place from 1) and its text. */
export interface ProgramLine {
  number: number;
  text: string;
}

export interface Program {
  language: CodeLanguage;
  lines: ProgramLine[];
  /** The statement prints a number before each line, so «line 9» in the answer names one of them. */
  numbered: boolean;
}

/** A piece of a line of words and code: the code drawn in the editor's type and colours. */
export interface CodeRun {
  code: boolean;
  text: string;
}

/** A line of the program the answer changes, and what it becomes. */
export interface CodeFix {
  index: number;
  fixed: string;
}

const squash = (text: string) => text.replace(/\s+/g, " ").trim();
const numberedLine = /^\s*(\d{1,3})[.:|)]?(?:[ \t]+(.*))?$/;
const usesBraces = (language: CodeLanguage) => language !== "python" && language !== "plain";

/** The lines indented by their braces: the PDF's text keeps no indentation. */
function indentedByBraces(lines: string[]): string[] {
  let depth = 0;
  return lines.map((line) => {
    const text = line.trim();
    const closing = /^[}\])]/.test(text) ? 1 : 0;
    const indent = Math.max(0, depth - closing);
    for (const character of text.replace(/"(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*'/g, "")) {
      if (character === "{") depth += 1;
      else if (character === "}") depth = Math.max(0, depth - 1);
    }
    return " ".repeat(4 * indent) + text;
  });
}

function dedent(lines: string[]): string[] {
  const shared = lines.filter((line) => line.trim() !== "").map((line) => /^[ \t]*/.exec(line)![0].length);
  const common = shared.length > 0 ? Math.min(...shared) : 0;
  return lines.map((line) => line.slice(Math.min(common, /^[ \t]*/.exec(line)![0].length)).replace(/\s+$/, ""));
}

/** The longest run of lines numbered one after another (1, 2, 3…) with code in them. */
function numberedRun(lines: string[]): { first: number; numbers: number[]; texts: string[] } | null {
  let best: { first: number; numbers: number[]; texts: string[] } | null = null;
  let index = 0;
  while (index < lines.length) {
    const match = numberedLine.exec(lines[index]!);
    if (!match) {
      index += 1;
      continue;
    }
    const numbers = [Number(match[1])];
    const texts = [match[2] ?? ""];
    let end = index + 1;
    while (end < lines.length) {
      const next = numberedLine.exec(lines[end]!);
      if (!next || Number(next[1]) !== numbers[numbers.length - 1]! + 1) break;
      numbers.push(Number(next[1]));
      texts.push(next[2] ?? "");
      end += 1;
    }
    if (
      numbers.length >= 3 &&
      texts.some((text) => isStrongCode(text)) &&
      (!best || numbers.length > best.numbers.length)
    )
      best = { first: index, numbers, texts };
    index = end;
  }
  return best;
}

export const CodeExercise = {
  /**
   * The program in a statement: numbered lines («9 String label = avg;»), or else the first block of code the
   * statement holds. Null when there is none of at least three lines.
   */
  program(statement: string): Program | null {
    const lines = statement.replace(/\r/g, "").split("\n");
    const run = numberedRun(lines);
    if (run) {
      const language = CodeLanguages.guess(run.texts.join("\n"));
      const texts = usesBraces(language) ? indentedByBraces(run.texts) : dedent(run.texts);
      return {
        language,
        lines: texts.map((text, at) => ({ number: run.numbers[at]!, text })),
        numbered: true,
      };
    }
    const block = CodeText.segments(statement).find((segment) => segment.kind === "code");
    if (!block || block.kind !== "code") return null;
    const code = block.block.code.split("\n");
    if (code.filter((line) => line.trim() !== "").length < 3) return null;
    return {
      language: block.block.language,
      lines: code.map((text, at) => ({ number: at + 1, text })),
      numbered: false,
    };
  },

  /** The lines a quote is on: the line that holds it, or each line of a quote that spans several. */
  linesOf(program: Program, quote: string): number[] {
    const wanted = squash(quote);
    if (wanted.length < 3) return [];
    const holding = program.lines.findIndex((line) => squash(line.text).includes(wanted));
    if (holding >= 0) return [holding];
    return program.lines
      .map((line, index) => ({ text: squash(line.text), index }))
      .filter((line) => line.text.length >= 4 && wanted.includes(line.text))
      .map((line) => line.index);
  },

  /** The lines a text names by number («Line 9», «linhas 8 e 9», «lines 3-5»), when the program prints numbers. */
  namedLines(program: Program, text: string): number[] {
    if (!program.numbered) return [];
    const found = new Set<number>();
    const pattern = /\b(?:lines?|linhas?)\s+(\d{1,3})(?:\s*(-|–|to|a|and|e|,)\s*(\d{1,3}))?/giu;
    for (const match of text.matchAll(pattern)) {
      const from = Number(match[1]);
      const to = match[3] !== undefined ? Number(match[3]) : from;
      const range = match[2] !== undefined && /^(?:-|–|to|a)$/u.test(match[2]);
      const numbers =
        range && to >= from && to - from <= 20 ? Array.from({ length: to - from + 1 }, (_, i) => from + i) : [from, to];
      for (const number of numbers) {
        const index = program.lines.findIndex((line) => line.number === number);
        if (index >= 0) found.add(index);
      }
    }
    return [...found].sort((a, b) => a - b);
  },

  /** The code a text quotes: fenced lines, `backticked` pieces, and the code in a LaTeX `\text{…}` or `\texttt{…}`. */
  snippets(text: string): string[] {
    const found: string[] = [];
    for (const segment of CodeText.segments(text)) {
      if (segment.kind === "code") found.push(...segment.block.code.split("\n"));
    }
    for (const match of text.matchAll(/`([^`\n]+)`/g)) found.push(match[1]!);
    for (const group of textGroups(text)) found.push(group);
    return found.map((piece) => piece.trim()).filter((piece) => piece !== "" && looksLikeCode(piece, "generic"));
  },

  /**
   * What the answer changes: for each line it is about, the first piece of code in the answer and the steps that
   * assigns the same name or calls the same thing in another way («String label = avg;» → «String label =
   * String.valueOf(avg);»). At most one per line, and at most two in all.
   */
  fixes(program: Program, lines: readonly number[], sources: readonly string[]): CodeFix[] {
    const snippets = sources.flatMap((source) => CodeExercise.snippets(source));
    const candidates = lines.length > 0 ? lines : program.lines.map((_, index) => index);
    const fixes: CodeFix[] = [];
    for (const index of candidates) {
      const line = program.lines[index]!;
      const head = statementHead(line.text);
      if (head === null) continue;
      const fixed = snippets.find(
        (snippet) =>
          statementHead(snippet) === head && squash(snippet) !== squash(line.text) && !snippet.includes("\n"),
      );
      if (fixed) fixes.push({ index, fixed: squash(fixed) });
      if (fixes.length === 2) break;
    }
    return fixes;
  },

  /**
   * A LaTeX line that is only words, code and arrows as words and code: `\text{double} \not\to \text{String}` →
   * «double», «↛», «String», with the code marked. Null when it has maths in it (a fraction, a power…).
   */
  runs(latex: string, language: CodeLanguage): CodeRun[] | null {
    const runs: CodeRun[] = [];
    const push = (code: boolean, text: string) => {
      if (text === "") return;
      const last = runs[runs.length - 1];
      if (last && last.code === code && !code) last.text += text;
      else runs.push({ code, text });
    };
    let index = 0;
    const source = latex.trim();
    while (index < source.length) {
      const rest = source.slice(index);
      const group = /^\\(?:text|texttt|mathtt|textbf|mathrm|textit|mathbf|code)\s*\{/.exec(rest);
      if (group) {
        const end = closingBrace(source, index + group[0].length - 1);
        if (end < 0) return null;
        const content = unescaped(source.slice(index + group[0].length, end));
        const typewriter = /^\\(?:texttt|mathtt|code)/.test(group[0]);
        if (typewriter || looksLikeCode(content, language)) {
          const lead = /^\s*/.exec(content)![0];
          const trail = /\s*$/.exec(content)![0];
          push(false, lead);
          push(true, content.trim());
          push(false, trail);
        } else push(false, content);
        index = end + 1;
        continue;
      }
      const symbol = symbolAt(rest);
      if (symbol) {
        push(false, symbol.text);
        index += symbol.length;
        continue;
      }
      const character = source[index]!;
      if (character === "\\" || character === "^" || character === "_" || character === "{" || character === "}")
        return null;
      push(false, character);
      index += 1;
    }
    if (runs.length === 0) return null;
    // Spaces between pieces kept to one, and none at the ends.
    const tidy = runs
      .map((run) => (run.code ? run : { ...run, text: run.text.replace(/\s+/g, " ") }))
      .filter((run) => run.code || run.text !== "");
    if (tidy.length > 0 && !tidy[0]!.code) tidy[0] = { ...tidy[0]!, text: tidy[0]!.text.trimStart() };
    const last = tidy[tidy.length - 1];
    if (last && !last.code) tidy[tidy.length - 1] = { ...last, text: last.text.trimEnd() };
    return tidy.filter((run) => run.text !== "");
  },

  /** Runs on lines of their own: a new line after a «;» or a full stop between words, each new line in capitals. */
  lines(runs: readonly CodeRun[]): CodeRun[][] {
    const lines: CodeRun[][] = [[]];
    for (const run of runs) {
      if (run.code) {
        lines[lines.length - 1]!.push(run);
        continue;
      }
      const pieces = run.text.split(/;\s*|(?<=\.)\s+(?=\p{Lu})/u);
      pieces.forEach((piece, at) => {
        if (at > 0) lines.push([]);
        if (piece !== "") lines[lines.length - 1]!.push({ code: false, text: piece });
      });
    }
    return lines
      .map((line, at) => {
        const trimmed = [...line];
        const first = trimmed[0];
        // A line the text was split into starts as a sentence does («fix: …» → «Fix: …»); the first is left as written.
        if (first && !first.code && at > 0) {
          const text = first.text.trimStart();
          trimmed[0] = { code: false, text: text.charAt(0).toUpperCase() + text.slice(1) };
        }
        const last = trimmed[trimmed.length - 1];
        if (last && !last.code) trimmed[trimmed.length - 1] = { code: false, text: last.text.trimEnd() };
        const head = trimmed[0];
        if (head && !head.code) trimmed[0] = { code: false, text: head.text.trimStart() };
        return trimmed.filter((run) => run.text !== "");
      })
      .filter((line) => line.length > 0);
  },
};

/** The name a statement assigns (`String label`), or what it calls (`System.out.println`); null for anything else. */
function statementHead(code: string): string | null {
  const text = squash(code).replace(/;$/, "");
  const assignment = /^(.+?)\s*(?<![=!<>+\-*/%&|^])=(?!=)/.exec(text);
  if (assignment) return squash(assignment[1]!);
  const call = /^([A-Za-z_][\w.]*)\s*\(/.exec(text);
  if (call && !/^(?:if|for|while|switch|return)$/.test(call[1]!)) return call[1]!;
  return null;
}

/** Code, and not a sentence: a statement or a call, or one word the language reserves or a type («double», «String»). */
function looksLikeCode(text: string, language: CodeLanguage): boolean {
  const trimmed = text.trim();
  if (trimmed === "") return false;
  // A sentence: three words in a row with no code mark between them.
  if (/\p{L}{2,}\s+\p{L}{2,}\s+\p{L}{2,}/u.test(trimmed) && !/[;{}()=]/.test(trimmed)) return false;
  if (isStrongCode(trimmed) || /;\s*$/.test(trimmed)) return true;
  if (/^[A-Za-z_][\w.]*\([^()]*\)$/.test(trimmed)) return true;
  if (isCodeLike(trimmed, null) && /[;(){}[\]]|==|!=|\+\+|--|\.\w+\(/.test(trimmed)) return true;
  if (/^[A-Za-z_]\w*$/.test(trimmed)) {
    const tokens = codeTokens(trimmed, language === "plain" ? "generic" : language);
    return tokens.length === 1 && (tokens[0]!.kind === "keyword" || tokens[0]!.kind === "type");
  }
  return false;
}

/** The index of the brace closing the one at `open`, or -1. */
function closingBrace(text: string, open: number): number {
  let depth = 0;
  for (let index = open; index < text.length; index += 1) {
    const character = text[index]!;
    if (character === "\\") {
      index += 1;
      continue;
    }
    if (character === "{") depth += 1;
    else if (character === "}") {
      depth -= 1;
      if (depth === 0) return index;
    }
  }
  return -1;
}

function unescaped(text: string): string {
  return text
    .replace(/\\([{}_&%#$])/g, "$1")
    .replace(/\\textbackslash(?![A-Za-z])\s*/g, "\\")
    .replace(/\\(?:textasciitilde|sim)(?![A-Za-z])\s*/g, "~")
    .replace(/\\textasciicircum(?![A-Za-z])\s*/g, "^");
}

/** The contents of every `\text{…}`-like group in a text (its LaTeX), each once. */
function textGroups(text: string): string[] {
  const found: string[] = [];
  const pattern = /\\(?:text|texttt|mathtt|code)\s*\{/g;
  for (const match of text.matchAll(pattern)) {
    const open = match.index + match[0].length - 1;
    const end = closingBrace(text, open);
    if (end > open) found.push(unescaped(text.slice(open + 1, end)));
  }
  return found;
}

/** The arrows, spaces and signs a line of words may have between its pieces, as they read. */
function symbolAt(rest: string): { text: string; length: number } | null {
  const table: [RegExp, string][] = [
    [/^\\not\s*\\(?:to|rightarrow|longrightarrow)(?![A-Za-z])/, " ↛ "],
    [/^\\not\s*\\Rightarrow(?![A-Za-z])/, " ⇏ "],
    [/^\\not\s*=/, " ≠ "],
    [/^\\nrightarrow(?![A-Za-z])/, " ↛ "],
    [/^\\nRightarrow(?![A-Za-z])/, " ⇏ "],
    [/^\\(?:to|rightarrow|longrightarrow)(?![A-Za-z])/, " → "],
    [/^\\(?:Rightarrow|implies|Longrightarrow)(?![A-Za-z])/, " ⇒ "],
    [/^\\(?:leftarrow|gets)(?![A-Za-z])/, " ← "],
    [/^\\(?:neq|ne)(?![A-Za-z])/, " ≠ "],
    [/^\\(?:q?quad)(?![A-Za-z])/, " "],
    [/^\\[,;:>! ]/, " "],
    [/^\\\\/, "; "],
    [/^\\(?:begin|end)\{(?:aligned|gathered|align\*?|gather\*?|array\}\{[lcr|]*)\}/, ""],
    [/^&/, ""],
    [/^~/, " "],
    [/^\\([{}_&%#$])/, "$1"],
  ];
  for (const [pattern, text] of table) {
    const match = pattern.exec(rest);
    if (match) return { text: text === "$1" ? match[1]! : text, length: match[0].length };
  }
  return null;
}
