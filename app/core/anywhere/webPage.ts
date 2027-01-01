// The question clicked on a web page, from the page's pieces as its accessibility tree gives them
// (`WebPageReader.swift`): where each run of text stands, the block it is in, and what it is. The older block reader
// (`uiaQuestion.ts`) saw one element's text joined in a single line: a study page with two exercises came as one
// question, and exponents and fractions were lost (live, Safari, 2027-01-01).

import type { Rect } from "../pdf/page";
import { characterCount } from "./questionBand";

/** A formula's tree, as the page's MathML (KaTeX, MathJax) gives it. */
export interface MathNode {
  text?: string;
  kind?: string;
  parts?: Record<string, MathNode>;
  children?: MathNode[];
}

export interface PagePiece {
  text: string;
  kind: "text" | "marker" | "image" | "choice" | "button" | "field" | "math";
  frame: Rect;
  /** Pieces of the same paragraph, or the same table row, share it. */
  block: number;
  /** The boxes it is in, from the page down. */
  path: number[];
  heading?: boolean;
  link?: boolean;
  script?: "sup" | "sub";
  row?: number;
  column?: number;
  math?: MathNode;
}

export interface WebPage {
  pieces: PagePiece[];
}

export interface PageQuestion {
  text: string;
  frame: Rect;
  hasImage: boolean;
  /** The clicked line's own text: the part asked. */
  focus: string;
  /** Where its sentences, options and table rows stand (not a drawing's short labels): ink around one is no drawing. */
  textFrames: Rect[];
}

// MARK: Formulas in a line

const raised: Record<string, string> = Object.fromEntries(
  [..."0123456789+-−=()nixyabcdefghjklmoprstuvwz"].map((ch, index) => [
    ch,
    [..."⁰¹²³⁴⁵⁶⁷⁸⁹⁺⁻⁻⁼⁽⁾ⁿⁱˣʸᵃᵇᶜᵈᵉᶠᵍʰʲᵏˡᵐᵒᵖʳˢᵗᵘᵛʷᶻ"][index]!,
  ]),
);
const lowered: Record<string, string> = Object.fromEntries(
  [..."0123456789+-−=()aeoxhklmnpstijruv"].map((ch, index) => [ch, [..."₀₁₂₃₄₅₆₇₈₉₊₋₋₌₍₎ₐₑₒₓₕₖₗₘₙₚₛₜᵢⱼᵣᵤᵥ"][index]!]),
);

/** An exponent or an index in its own small letters when each has one («10²³», «H₂O»), else after «^» or «_». */
function script(text: string, which: "sup" | "sub"): string {
  const trimmed = text.trim();
  if (trimmed === "") return "";
  if (which === "sup" && /^[′″‴'°]+$/u.test(trimmed)) return trimmed;
  const table = which === "sup" ? raised : lowered;
  const letters = [...trimmed.replace(/ /gu, "")];
  if (letters.every((ch) => table[ch] !== undefined)) return letters.map((ch) => table[ch]).join("");
  const sign = which === "sup" ? "^" : "_";
  return letters.length === 1 ? sign + trimmed : `${sign}(${trimmed})`;
}

/** Invisible operators: «apply function», «times», «separator», «plus». */
const invisible = /[\u2061-\u2064\u200B-\u200D\uFEFF]/gu;
/** Chrome gives a formula's letters in the mathematical alphabet («𝑦», «ℎ»): the plain ones, which are searched, checked
 * and lowered to an index like any other. */
const plainLetters = (text: string) =>
  text.replace(/[\u{1D400}-\u{1D7FF}]/gu, (letter) => letter.normalize("NFKC")).replace(/\u210E/gu, "h");
const spaced = /^[+\-−±∓=≠<>≤≥≈≡∼→←⇒⇔⟹⟺×·⋅÷∈∉⊂⊆∪∩∧∨]$/u;

/** One factor, which needs no brackets over or under a fraction's bar: «x», «12», «x²», «(x+1)». */
function isSingle(text: string): boolean {
  if (/^[\p{L}\p{N}_.,′″‴⁰¹²³⁴⁵⁶⁷⁸⁹⁺⁻ⁿˣʸ₀₁₂₃₄₅₆₇₈₉]+$/u.test(text)) return true;
  if (!text.startsWith("(") || !text.endsWith(")")) return false;
  let depth = 0;
  for (let at = 0; at < text.length; at += 1) {
    if (text[at] === "(") depth += 1;
    else if (text[at] === ")") depth -= 1;
    if (depth === 0) return at === text.length - 1;
  }
  return false;
}
const grouped = (text: string) => (isSingle(text) ? text : `(${text})`);

/** A formula written in a line: «(x² − 1)/(x + 2) = √(x + 1)». */
export function mathLine(node: MathNode): string {
  return write(node).replace(/ {2,}/gu, " ").trim();
}

/** «lim», «log», a sum's sign with its bounds: apart from what it applies to. */
const afterName = (base: string) => (/\p{L}{2,}$|[∑∏∫∮]$/u.test(base) ? " " : "");

/** Over a letter: a bar, a hat, a tilde, an arrow, dots. */
const accents = new Set(["‾", "¯", "^", "ˆ", "~", "˜", "→", "\u20D7", "˙", "¨"]);

function write(node: MathNode | undefined): string {
  if (!node) return "";
  if (node.text !== undefined) return plainLetters(node.text.replace(invisible, ""));
  const part = (name: string) => write(node.parts?.[name]).trim();
  switch (node.kind) {
    case "Fraction":
      return `${grouped(part("numerator"))}/${grouped(part("denominator"))}`;
    case "SubscriptSuperscript":
      return part("base") + script(part("sub"), "sub") + script(part("sup"), "sup") + afterName(part("base"));
    case "UnderOver": {
      const over = part("over");
      // A bar, a hat or an arrow over a letter: an accent, not a bound.
      if (over !== "" && !node.parts?.under && accents.has(over))
        return part("base") + ({ "→": "\u20D7", "\u20D7": "\u20D7", "~": "\u0303", "˜": "\u0303" }[over] ?? "\u0304");
      return part("base") + script(part("under"), "sub") + script(over, "sup") + afterName(part("base"));
    }
    case "SquareRoot":
      return "√" + grouped(joined(node.children).trim());
    case "Root": {
      const index = part("index");
      const inside = joined((node.children ?? []).filter((child) => write(child).trim() !== index)).trim();
      return (({ "3": "∛", "4": "∜" }[index] as string | undefined) ?? script(index, "sup") + "√") + grouped(inside);
    }
    case "Table":
      return (node.children ?? []).map((row) => write(row).trim()).join("; ");
    case "TableRow":
      return (node.children ?? []).map((cell) => write(cell).trim()).join(", ");
    default:
      return joined(node.children);
  }
}

/** Symbols in a row: a space each side of a sign between two terms, and after a function's name. */
function joined(children: readonly MathNode[] | undefined): string {
  let out = "";
  for (const child of children ?? []) {
    const text = write(child);
    const bare = text.trim();
    if (bare === "") {
      if (text !== "" && !out.endsWith(" ")) out += " ";
      continue;
    }
    if (spaced.test(bare)) {
      // A sign in front («−x», «(−3»), not between two terms.
      const before = out.trimEnd();
      const leads = /^[+\-−±∓]$/u.test(bare) && (before === "" || /[([{=<>≤≥,;/]$/u.test(before));
      out = leads ? out + bare : `${before} ${bare} `;
    } else if (/^[,;]$/u.test(bare)) out = `${out.trimEnd()}${bare} `;
    else {
      // «sin x», «ln 2», «2 sin x»: a name of several letters apart from the letters beside it.
      const named = /(?:^|[^\p{L}])\p{L}{2,}$/u.test(out) && /^[\p{L}\p{N}√]/u.test(bare);
      const names = /^\p{L}{2,}/u.test(bare) && child.kind !== "Row" && /[\p{L}\p{N})\]⁰¹²³⁴⁵⁶⁷⁸⁹ˣʸⁿ]$/u.test(out);
      out += (named || names ? " " : "") + bare + (/\s$/u.test(text) ? " " : "");
    }
  }
  return out;
}

// MARK: Lines

interface Line {
  text: string;
  frame: Rect;
  path: number[];
  heading: boolean;
  /** The number of a list's item («3.»), or a question's own («Exercise 2», «4)»). */
  label: "named" | "numbered" | null;
  option: boolean;
  table: boolean;
  image: boolean;
  button: boolean;
  link: boolean;
  formula: boolean;
  marker: string | null;
}

const namedLabel =
  /^\s*(?:Questão|Questao|Pergunta|Exercício|Exercicio|Problema|Question|Exercise|Problem|Pregunta|Ejercicio|Exercice|Aufgabe)\s+(?:n\.?[ºo°]?\s*)?\d{1,3}\b/iu;
const numberLabel = /^\s*\(?\d{1,3}(?:[.)](?!\d)|\s*[–—-]\s)/u;
const optionStart = /^\s*(?:[•◦○●▪☐]\s*)?\(?[A-Ha-h][.)]/u;
/** «A Chile», «B Brasil»: a letter with no dot, an option only beside others («A Cordilheira…» is a sentence). */
const bareOption = /^\s*([A-H])\s(?=[\p{Lu}\p{N}])/u;
/** A link that opens the answer, or the empty line for it: not the question's words. */
const answerLink =
  /^(?:(?:ver|mostrar|esconder|show|see|view|reveal|hide)\s+(?:a\s+|the\s+)?(?:resposta|resolução|solução|answer|solution)s?|(?:resposta|answer)\s*:?)$/iu;
const partStart = /^\s*\(?(?:[a-h]|[ivx]{1,4})[.)]\s/u;

const union = (a: Rect, b: Rect): Rect => {
  const x = Math.min(a.x, b.x);
  const y = Math.min(a.y, b.y);
  return {
    x,
    y,
    width: Math.max(a.x + a.width, b.x + b.width) - x,
    height: Math.max(a.y + a.height, b.y + b.height) - y,
  };
};
const isSeen = (frame: Rect) => frame.width > 1 && frame.height > 1;
/** Scrolled out of the window: Chrome flattens its box on the window's edge, with its real width. Words hidden for
 * screen readers are a point wide. */
const isScrolledOut = (frame: Rect) => frame.width > 1 && frame.height === 0;
/** A formula and the words on its row, whatever boxes the page puts around it. */
const isBeside = (previous: PagePiece, piece: PagePiece): boolean => {
  // An option's letter in a box of its own beside its words («b.», «2,0 A»).
  const isLetter = previous.kind === "text" && /^\s*\(?[A-Ha-h][.)]\s*$/u.test(previous.text);
  if ((previous.kind === "math") === (piece.kind === "math") && !isLetter) return false;
  if ([previous, piece].some((each) => (each.kind !== "math" && each.kind !== "text") || !isSeen(each.frame)))
    return false;
  const gap = piece.frame.x - previous.frame.x - previous.frame.width;
  const middle = piece.frame.y + piece.frame.height / 2;
  const inside = Math.min(previous.path.length, piece.path.length);
  return (
    gap > -4 &&
    gap < 10 &&
    Math.abs(middle - previous.frame.y - previous.frame.height / 2) < previous.frame.height / 2 &&
    shared(previous.path, piece.path) === inside
  );
};

/** The page's pieces as the lines and paragraphs a reader sees, in order. */
function linesOf(pieces: readonly PagePiece[]): Line[] {
  const lines: Line[] = [];
  let line: (Line & { block: number; last: PagePiece }) | null = null;
  const flush = () => {
    if (!line) return;
    const { block: _block, last: _last, ...kept } = line;
    line = null;
    kept.text = kept.text
      // A program's own indentation stays.
      .replace(/\u00A0/gu, " ")
      .replace(/(?<=\S)[ \t]+/gu, " ")
      .replace(/ ([.,;:!?)])(?=\s|$)/gu, "$1")
      // The star of a form's compulsory question.
      .replace(/(?<=[?.:]) \*$/u, "")
      .trim();
    if (kept.text === "" && !kept.image && !kept.button) return;
    // The same star in a box of its own.
    if (kept.text === "*") return;
    // A list's number on a line of its own is the next line's.
    const marker = lines[lines.length - 1];
    if (marker && marker.marker !== null && marker.text === "" && !kept.button) {
      lines.pop();
      kept.marker = marker.marker;
    }
    lines.push(kept);
  };
  for (const piece of pieces) {
    // Put aside for screen readers only, or hidden: not on the page the student sees. A formula's tree often is.
    if (piece.kind === "text" && !isSeen(piece.frame) && !isScrolledOut(piece.frame)) continue;
    if (piece.kind === "field") continue;
    let text = piece.kind === "math" ? mathLine(piece.math ?? {}) : plainLetters(piece.text.replace(invisible, ""));
    if (piece.kind === "image") text = describes(text) ? text : "";
    if (piece.kind === "marker") text = "";
    if (piece.script) text = script(text, piece.script);
    const previous: PagePiece | undefined = line?.last;
    const below =
      previous &&
      isSeen(previous.frame) &&
      isSeen(piece.frame) &&
      piece.frame.y >= previous.frame.y + previous.frame.height - 2;
    if (line && previous && line.block !== piece.block && isBeside(previous, piece)) line.block = piece.block;
    // A line break inside a paragraph: the next words start lower with no space between them, which a line that only
    // wraps has.
    const breaks =
      below && previous.kind === "text" && piece.kind === "text" && !/\s$/u.test(previous.text) && !/^\s/u.test(text);
    if (!line || line.block !== piece.block || breaks || piece.kind === "button") {
      flush();
      line = {
        text: "",
        frame: piece.frame,
        path: piece.path,
        heading: false,
        label: null,
        option: false,
        table: false,
        image: false,
        button: false,
        link: true,
        formula: true,
        marker: null,
        block: piece.block,
        last: piece,
      };
    }
    if (piece.kind === "marker") line.marker = piece.text.trim();
    if (piece.kind === "choice") {
      line.option = true;
      // Its words are read beside it on most pages; a page that gives only the button's name has them there.
      const words = piece.text.trim();
      const beside = pieces.some(
        (other) => other.block === piece.block && other.kind !== "choice" && other.text.trim() !== "",
      );
      text = beside ? "" : words;
    }
    if (piece.kind === "image" && text === "") line.image = true;
    if (piece.kind === "button") line.button = true;
    if (piece.heading) line.heading = true;
    if (piece.kind !== "math" && text.trim() !== "") line.formula = false;
    if (!piece.link) line.link = false;
    if (piece.row !== undefined) {
      line.table = true;
      if (line.last.column !== undefined && line.last.column !== piece.column && line.text !== "") text = " | " + text;
    }
    // A formula and the words beside it, or a picture's words: apart; a piece of the same word: as they come.
    const apart =
      line.text !== "" && !/\s$/u.test(line.text) && !/^[\s.,;:!?)]/u.test(text) && piece.script === undefined;
    if (apart && (piece.kind === "math" || line.last.kind === "math" || piece.kind === "image" || below))
      line.text += " ";
    line.text += text;
    if (isSeen(piece.frame)) line.frame = isSeen(line.frame) ? union(line.frame, piece.frame) : piece.frame;
    line.last = piece;
  }
  flush();
  for (const each of lines) {
    const number = each.marker !== null && /^\(?\d{1,3}[.)]?$/u.test(each.marker);
    if (namedLabel.test(each.text)) each.label = "named";
    else if (number || (numberLabel.test(each.text) && !each.table)) each.label = "numbered";
    if (number && !numberLabel.test(each.text)) each.text = `${each.marker!.replace(/[.)]$/u, "")}. ${each.text}`;
    else if (each.marker !== null && /^\(?[a-zA-Z]{1,4}[.)]?$/u.test(each.marker))
      each.text = `${each.marker.replace(/[.)]$/u, "")}) ${each.text}`;
  }
  return lines;
}

/** A formula's picture carries its formula as its words; a figure's description is not part of the question. */
const describes = (text: string) => text !== "" && characterCount(text) <= 120 && /[=+−^\\]/u.test(text);

/** What a quiz says about a question beside its number (Moodle): its state and its marks, not the question. */
const quizState =
  /^(?:por responder|ainda não respondida|não respondida|respondida|resposta guardada|incompleto|correta?|incorreta?|parcialmente correta?|nota:?\s.*|pontuou\s.*|(?:destacar|marcar|remover destaque) .{0,20}pergunta|not yet answered|not answered|answered|answer saved|incomplete|correct|incorrect|partially correct|marked out of\s.*|mark\s[\d.,]+ out of\s.*|flag question|remove flag|\d+ (?:points?|pontos?))$/iu;

// MARK: The question

/** How many boxes two lines share. */
const shared = (a: readonly number[], b: readonly number[]) => {
  let count = 0;
  while (count < a.length && count < b.length && a[count] === b[count]) count += 1;
  return count;
};

/** The line clicked: the one under the point, else the nearest. */
function clickedLine(lines: readonly Line[], point: { x: number; y: number }): number {
  let best = -1;
  let least = Infinity;
  const middle = (line: Line) => Math.abs(line.frame.y + line.frame.height / 2 - point.y);
  lines.forEach((line, index) => {
    if (line.button || !isSeen(line.frame)) return;
    const dx = Math.max(line.frame.x - point.x, 0, point.x - line.frame.x - line.frame.width);
    const dy = Math.max(line.frame.y - point.y, 0, point.y - line.frame.y - line.frame.height);
    const distance = Math.hypot(dx, 2 * dy);
    // Two lines over the point (a tall sum reaches into the next line): the one whose middle is nearer.
    if (distance < least || (distance === least && best >= 0 && middle(line) < middle(lines[best]!))) {
      least = distance;
      best = index;
    }
  });
  return least <= 160 ? best : -1;
}

/** Which lines are options: an option's button, a letter in front, or one of a run of short lines under a question. */
function markOptions(lines: Line[]): void {
  lines.forEach((line, index) => {
    if (line.option || line.heading || line.label !== null || line.table || line.button) return;
    const bare = bareOption.exec(line.text)?.[1];
    const beside = [lines[index - 1], lines[index + 1]].map((other) => bareOption.exec(other?.text ?? "")?.[1]);
    if (bare && characterCount(line.text) <= 80 && beside.some((other) => other && other !== bare)) line.option = true;
    if (optionStart.test(line.text) && !partStart.test(line.text)) line.option = true;
    if (!line.text.endsWith("?")) return;
    // «Filipinas», «Indonésia», «Maldivas» under «Qual é o maior arquipélago do mundo?».
    const run: Line[] = [];
    for (const next of lines.slice(index + 1)) {
      if (next.heading || next.label !== null || next.table || next.button || next.image) break;
      if (characterCount(next.text) > 60 || /[?:]$/u.test(next.text)) break;
      run.push(next);
    }
    const inView = run.filter((each) => isSeen(each.frame));
    const even = inView.every((each) => Math.abs(each.frame.height - inView[0]!.frame.height) < 6);
    if (run.length >= 2 && run.length <= 8 && even) for (const each of run) each.option = true;
  });
}

/** The lines of the question at `at`, first and last. */
function rangeOf(lines: readonly Line[], at: number): [number, number] {
  // Questions named «Exercise 2» hold the numbered ones inside them; else each number starts one.
  const above = lines.slice(0, at + 1);
  const wanted = above.some((line) => line.label === "named") ? "named" : "numbered";
  let label = -1;
  above.forEach((line, index) => {
    if (line.label === wanted) label = index;
  });
  const starts = (line: Line) => line.label === "named" || (line.label === "numbered" && wanted === "numbered");
  if (label >= 0) {
    // A heading after the question and before the click: the click is on something else («Solutions», «Comments»).
    const passed = lines.slice(label + 1, at + 1).findIndex((line, offset) => line.heading && offset > 0);
    if (passed < 0) {
      let last = at;
      const box = shared(lines[label]!.path, lines[Math.min(label + 1, lines.length - 1)]!.path);
      for (let next = at + 1; next < lines.length; next += 1) {
        const line = lines[next]!;
        // An answer shown by its button, the next question, another heading, or the page's end: not the question.
        if (starts(line) || line.button || (line.heading && next > label + 1)) break;
        if (shared(lines[label]!.path, line.path) < Math.min(box, lines[label]!.path.length - 1)) break;
        last = next;
      }
      return [label, last];
    }
  }
  // No number: the paragraph clicked, or the question over the options clicked, with what belongs to it below.
  let first = at;
  while (first > 0 && lines[first]!.option && !starts(lines[first - 1]!) && !lines[first - 1]!.button) first -= 1;
  // A formula or a table by itself is asked about by the words over it.
  while (first > 0 && (lines[first]!.formula || lines[first]!.table || lines[first]!.image)) {
    if (lines[first - 1]!.heading || lines[first - 1]!.button) break;
    first -= 1;
  }
  let last = at;
  for (let next = Math.max(at, first) + 1; next < lines.length; next += 1) {
    const line = lines[next]!;
    if (starts(line) || line.heading || line.button) break;
    const follows = line.option || line.formula || line.table || line.image || partStart.test(line.text);
    if (!follows && !/:$/u.test(lines[next - 1]!.text)) break;
    last = next;
  }
  return [first, last];
}

/**
 * The question at `point`: from its number to the next one's, or, on a page with no numbers, the paragraph clicked
 * with its options, formula, table or figure. Null when nothing there reads like text.
 */
export function questionInPage(page: WebPage, point: { x: number; y: number }): PageQuestion | null {
  const lines = linesOf(page.pieces);
  markOptions(lines);
  const at = clickedLine(lines, point);
  if (at < 0) return null;
  const [first, last] = rangeOf(lines, at);
  const kept = lines
    .slice(first, last + 1)
    .filter((line, index) => !line.button && !(index > 0 && index < 6 && !line.option && quizState.test(line.text)));
  // The page's own counters after the options («01», «13», «3 / 10») and the way to its answer.
  const isAside = (line: Line) =>
    !line.table && !line.option && !line.image && (/^\d[\d\s/|]{0,8}$/u.test(line.text) || answerLink.test(line.text));
  while (kept.length > 1 && isAside(kept[kept.length - 1]!)) kept.pop();
  const text = kept
    .map((line) => line.text)
    .filter((line) => line !== "")
    .join("\n");
  if (characterCount(text) < 12) return null;
  const frames = kept.map((line) => line.frame).filter(isSeen);
  return {
    text: Array.from(text).slice(0, 4000).join(""),
    frame: frames.reduce(union),
    hasImage: kept.some((line) => line.image),
    focus: lines[at]!.text,
    textFrames: kept
      .filter((line) => line.option || line.table || line.label !== null || characterCount(line.text) > 12)
      .map((line) => line.frame)
      .filter(isSeen),
  };
}
