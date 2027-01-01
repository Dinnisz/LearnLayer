// Port of the platform-free parts of LearnLayer/Anywhere/AccessibilityReader.swift and AnywhereController.swift
// @ ref 2026-11-04: a question read from another app, cut to the one the student clicked, and the exam question it
// becomes. On Windows the text comes from UI Automation instead of the Accessibility API.

import type { Rect } from "../pdf/page";
import { inRomanSequence, romanSubPattern, type ExamQuestion } from "../problems/questionDetector";
import { normalizeText } from "../problems/textNormalizer";
import { characterCount } from "./questionBand";

/** A question read from another app at the point the student Alt-clicked. */
export interface ScreenQuestion {
  /** The question's text, as the app exposes it. */
  text: string;
  /** Where it is on screen: global coordinates, top-left origin. */
  frame: Rect;
  appName: string;
  /** The app's identity (its executable on Windows, its bundle on the Mac), when known. */
  bundleID: string | null;
  /** It contains a picture (a circuit, a graph): its text alone isn't enough. */
  hasImage: boolean;
  /** How it was read, for the hit-rate log. */
  method: string;
  /** The text right under the pointer, to tell which part ("b)") was clicked. */
  focus: string;
  /** The letter of the part clicked ("b", "ii"), seen where the lines stand on the picture; null when it is not known. */
  clickedPart?: string | null;
  /** A web page's reading: where its sentences, options and table rows stand. Ink around one is a card, not a drawing. */
  textFrames?: Rect[];
}

/** What `trimmed` needs of the region found on the picture. */
export interface RegionLabel {
  label: string | null;
  part: string | null;
  hasFigure: boolean;
  text: string;
  cut?: boolean;
}

/** The start of a whole question: "Pergunta 3", "Questão 2", "3.", "(2)", "I.2)". */
export const topLabel =
  /^[ \t]*(?:(?:Questão|Questao|Pergunta|Exercício|Exercicio|Problema|Question|Exercise|Problem)\s+\d{1,2}\b|[IVX]+\.\d+\)|\(?\d{1,2}[.)])/gmu;

const matchesOf = (pattern: RegExp, text: string) => [...text.matchAll(new RegExp(pattern.source, pattern.flags))];

const paragraphSeparator = String.fromCharCode(0x2029);

const isBreak = (unit: string) => unit === "\n" || unit === "\r" || unit === paragraphSeparator;

/** `NSString.paragraphRange(for:)` of an empty range at `index`: the paragraph with its line break. */
export function paragraphRange(text: string, index: number): { start: number; end: number } {
  let start = Math.max(0, Math.min(index, text.length));
  while (start > 0 && !isBreak(text[start - 1]!)) start -= 1;
  let end = Math.max(start, Math.min(index, text.length));
  while (end < text.length && !isBreak(text[end]!)) end += 1;
  if (end < text.length) end += text[end] === "\r" && text[end + 1] === "\n" ? 2 : 1;
  return { start, end };
}

/** The question's number in a label ("Questão 4" → 4). */
const numberIn = (label: string): number | null => {
  const groups = label.split(/\D+/u).filter((piece) => piece !== "");
  const last = groups[groups.length - 1];
  return last === undefined ? null : Number(last);
};

export const ScreenQuestions = {
  make(fields: Omit<ScreenQuestion, "focus" | "bundleID"> & Partial<Pick<ScreenQuestion, "focus" | "bundleID">>) {
    return { bundleID: null, focus: "", ...fields } satisfies ScreenQuestion;
  },

  /**
   * From the question label before `index` ("3.", "(a)", "Questão 2", "I.2)") to the next one, or the paragraphs
   * around it when there is none; at most ~2500 characters. Only whole questions start a new one: a sub-part ("b)")
   * stays with its statement, which it needs.
   */
  questionRange(text: string, index: number): { start: number; length: number } {
    const starts = matchesOf(topLabel, text).map((match) => match.index);
    let start: number | undefined;
    for (const location of starts) if (location <= index) start = location;
    if (start !== undefined && index - start < 2500) {
      const from = start;
      const end = starts.find((location) => location > from) ?? Math.min(text.length, from + 2500);
      return { start: from, length: Math.min(end, from + 2500) - from };
    }
    // No label: the paragraph at the point, with the one before it.
    const paragraph = paragraphRange(text, index);
    const before = paragraph.start > 0 ? paragraphRange(text, paragraph.start - 1) : paragraph;
    return { start: before.start, length: Math.min(paragraph.end - before.start, 2500) };
  },

  /**
   * Only the region's question, when the text read through UI Automation runs on into the next one (or starts at the
   * one before); a figure found in the region counts as the question's.
   */
  trimmed(read: ScreenQuestion, region: RegionLabel): ScreenQuestion {
    let kept = read.text;
    const whole = read.text;
    const starts = matchesOf(topLabel, whole);
    const wanted = region.label === null ? null : numberIn(region.label);
    if (starts.length >= 2 && wanted !== null) {
      let index = -1;
      starts.forEach((match, position) => {
        if (numberIn(match[0]) === wanted) index = position;
      });
      if (index >= 0) {
        const from = starts[index]!.index;
        const to = index + 1 < starts.length ? starts[index + 1]!.index : whole.length;
        const part = whole.slice(from, to).trim();
        // Only when the clicked line is in it, otherwise the two readings disagree. A focus longer than the part is
        // the whole page (one block for it), so it says nothing about where the click was.
        const clicked = Array.from(read.focus.trim()).slice(0, 40).join("");
        const focusIsWholeText = characterCount(read.focus) > characterCount(part);
        if (characterCount(part) >= 12 && (clicked === "" || focusIsWholeText || part.includes(clicked))) kept = part;
      }
    }
    // Text that still runs past the question, or starts at another one: the question as it was read from the
    // picture, never the page.
    const regionNumber = numberIn(region.label ?? "");
    if (regionNumber !== null && characterCount(region.text) >= 12) {
      const first = matchesOf(topLabel, kept)[0];
      const leading = first ? numberIn(first[0]) : null;
      const pageSized = characterCount(kept) > Math.max(600, characterCount(region.text) * 2);
      if (pageSized || (leading !== null && leading !== regionNumber)) kept = region.text;
    }
    // Told apart by bare numbers or lists of options (a SAT page): nothing in the text says where the question ends, so
    // a text well longer than the region's holds its neighbours too.
    if (
      region.cut === true &&
      characterCount(region.text) >= 12 &&
      characterCount(kept) > 1.25 * characterCount(region.text) + 12
    )
      kept = region.text;
    if (region.part !== null) kept = ScreenQuestions.keepingPart(region.part, kept);
    return {
      text: kept,
      frame: read.frame,
      appName: read.appName,
      bundleID: read.bundleID,
      hasImage: read.hasImage || region.hasFigure,
      method: read.method + "+region",
      focus: read.focus,
      clickedPart: read.clickedPart ?? null,
    };
  },

  /** A question's text cut to one numbered part ("2.1"): the statement above the first part, then that part alone. */
  keepingPart(part: string, text: string): string {
    const marker = "^[ \\t]*(?:[*★✱•▪■]\\s*)?";
    const all = [...text.matchAll(new RegExp(marker + "\\d{1,2}\\.(?:\\d{1,2}[.)]|\\(AE\\d{4}\\))", "gmu"))];
    const escaped = part.replace(/[.*+?^${}()|[\]\\]/gu, "\\$&");
    const mine = new RegExp(marker + escaped + "(?![0-9])", "mu").exec(text);
    const first = all[0];
    if (!mine || !first) return text;
    const next = all.find((match) => match.index > mine.index);
    const stem = text.slice(0, first.index).trim();
    const body = text.slice(mine.index, next?.index ?? text.length).trim();
    return stem === "" ? body : stem + "\n" + body;
  },

  /** Words that say the question is about a figure: look for one in the picture. */
  mentionsFigure(text: string): boolean {
    const lower = text.toLowerCase();
    return [
      "figura",
      "figure",
      "gráfico",
      "grafico",
      "graph",
      "circuito",
      "circuit",
      "diagrama",
      "diagram",
      "esquema",
      "tabela",
      "table",
      "imagem",
      "image",
    ].some((word) => lower.includes(word));
  },
};

const subPartPattern = new RegExp("^[ \\t]*(\\(?([a-h]|" + romanSubPattern + ")\\))[ \\t]", "gmu");
const leadingLabelPattern =
  /^\s*(?:(?:Questão|Pergunta|Exercício|Question|Exercise|Problem)\s+(\d{1,2})|([IVX]+\.\d+)\)|\(?(\d{1,2}(?:\.\d{1,2})*)[.)]|\(?([a-h])\))/u;

/** "a)", "(b)", "(iii)" at the start of a line, where each part begins. */
function partLabels(text: string): { label: string; location: number }[] {
  const matches = [...text.matchAll(subPartPattern)];
  const kept = inRomanSequence(matches.map((match) => match[2]!));
  return matches.flatMap((match, index) => (kept[index] ? [{ label: match[1]!, location: match.index }] : []));
}

/**
 * The lettered parts of a text that lost its line breaks («… malhas. b) Determine… c) Usando…», as Preview gives a
 * scanned page): "a", "b", "c"… in order, each after the one before, up to the first letter that is missing.
 */
function inlineParts(text: string): { label: string; location: number }[] {
  const parts: { label: string; location: number }[] = [];
  let from = 0;
  for (const letter of "abcdefgh") {
    const match = new RegExp(`(?<![\\p{L}\\p{N}(])\\(?${letter}\\)(?=\\s)`, "u").exec(text.slice(from));
    if (!match) break;
    parts.push({ label: match[0], location: from + match.index });
    from += match.index + match[0].length;
  }
  return parts;
}

/** A group's numbered items at the start of a line («2.1.», «★ 2.2.»), under its number `top` («2»). */
function decimalItems(text: string, top: string): { label: string; location: number }[] {
  if (!/^\d{1,2}$/u.test(top)) return [];
  const pattern = new RegExp(String.raw`^[ \t]*(?:[★*]\s*)?(${top}\.\d{1,2})[.)]?(?=\s)`, "gmu");
  return [...text.matchAll(pattern)].map((match) => ({
    label: `${match[1]!}.`,
    location: match.index + match[0].indexOf(match[1]!),
  }));
}

/** A part's letter at the start of a line: "b" for «b) Determine…», «(b) …». */
const partLetter = new RegExp("^\\s*\\(?([a-h]|" + romanSubPattern + ")\\)(?:\\s|$)", "u");

/** A part's mark whose letter came out as another sign: «•) Determine…» for «b) Determine…». */
const unreadLetter = /^\s*\(?[^\p{L}\p{N}\s()]\)\s/u;

/**
 * Each line's part letter; one that was misread is the letter missing between the parts above and below it («a)»,
 * «•)», «c)»), or null when the order doesn't say.
 */
function partLetters(lines: readonly { text: string; rect: Rect }[]): Map<{ text: string; rect: Rect }, string> {
  const marks = lines
    .filter((line) => partLetter.test(line.text) || unreadLetter.test(line.text))
    .sort((a, b) => a.rect.y - b.rect.y);
  const letters = new Map<{ text: string; rect: Rect }, string>();
  marks.forEach((line, index) => {
    const read = partLetter.exec(line.text)?.[1];
    if (read !== undefined) {
      letters.set(line, read);
      return;
    }
    const before = marks[index - 1];
    const above = before ? letters.get(before) : undefined;
    const after = marks[index + 1];
    const below = after ? partLetter.exec(after.text)?.[1] : undefined;
    const missing = above?.length === 1 ? String.fromCharCode(above.charCodeAt(0) + 1) : null;
    if (missing === null || !/^[b-h]$/u.test(missing)) return;
    if (below === undefined || below === String.fromCharCode(missing.charCodeAt(0) + 1)) letters.set(line, missing);
  });
  return letters;
}

/** The part a text is, when it is one part alone («b) Determine…»): what the app says stands under the pointer. */
function lonePartLetter(focus: string): string | null {
  const letter = partLetter.exec(focus)?.[1] ?? null;
  return letter !== null && inlineParts(focus).length < 2 && partLabels(focus).length < 2 ? letter : null;
}

/**
 * The letter of the part under `point`: the last one that starts at its height or above it, in the clicked question's
 * own lines. Null over the first part (the statement they share), so the whole question is asked.
 */
export function clickedPartLetter(
  lines: readonly { text: string; rect: Rect }[],
  point: { x: number; y: number },
): string | null {
  const heights = lines.map((line) => line.rect.height).sort((a, b) => a - b);
  const h = heights[Math.floor(heights.length / 2)] ?? 0;
  const letters = partLetters(lines);
  const above = lines
    .filter((line) => letters.has(line) && line.rect.y <= point.y + 0.3 * h)
    .sort((a, b) => a.rect.y - b.rect.y);
  const last = above[above.length - 1];
  if (!last) return null;
  // Parts side by side on one row («a) … b) …», read as two lines): the one the click is in, by its left edge.
  const row = above.filter((line) => Math.abs(line.rect.y - last.rect.y) < 0.6 * h).sort((a, b) => a.rect.x - b.rect.x);
  const mine = row.filter((line) => line.rect.x <= point.x + h).pop() ?? row[0]!;
  return letters.get(mine) ?? null;
}

/**
 * The strips of a question's picture that hold the statement and the clicked part, without its sister parts, as shares
 * of its height: a picture whose reading was set aside showed them all (Calculus 4 ii), live test 2026-12-31). Null
 * when the lines don't say it plainly: `label` is no part's letter, a part's letter is missing or the parts don't start
 * together, or something under the last one stands further left than it (a note for all of them).
 */
export function partStrips(
  lines: readonly { text: string; rect: Rect }[],
  frame: Rect,
  label: string,
): { from: number; to: number }[] | null {
  const wanted = partLetter.exec(label)?.[1];
  if (wanted === undefined || frame.height <= 0) return null;
  const heights = lines.map((line) => line.rect.height).sort((a, b) => a - b);
  const h = heights[Math.floor(heights.length / 2)] ?? 0;
  const letters = partLetters(lines);
  const parts = lines.filter((line) => letters.has(line)).sort((a, b) => a.rect.y - b.rect.y);
  const order = parts.map((line) => letters.get(line)!);
  const names = order[0] === "i" ? ["i", "ii", "iii", "iv", "v", "vi", "vii", "viii"] : [..."abcdefgh"];
  if (parts.length < 2 || !order.every((letter, index) => letter === names[index])) return null;
  const at = order.indexOf(wanted);
  if (at < 0) return null;
  // By the end of their mark: «i)» and «ii)» are set to the right, under one another.
  const left = Math.min(...parts.map((line) => line.rect.x));
  if (parts.some((line) => line.rect.x - left > 2 * h)) return null;
  const last = parts[parts.length - 1]!;
  if (lines.some((line) => line.rect.y > last.rect.y + 0.5 * h && line.rect.x < left - 0.5 * h)) return null;
  // Cut half way through the white between two lines.
  const cut = (line: { rect: Rect }) => {
    const above = lines.filter((other) => other.rect.y + other.rect.height / 2 < line.rect.y);
    const over = Math.max(frame.y, ...above.map((other) => other.rect.y + other.rect.height));
    return (Math.min(over, line.rect.y) + line.rect.y) / 2;
  };
  const share = (y: number) => Math.min(1, Math.max(0, (y - frame.y) / frame.height));
  const next = parts[at + 1];
  const mine = { from: share(cut(parts[at]!)), to: next ? share(cut(next)) : 1 };
  const statement = { from: 0, to: share(cut(parts[0]!)) };
  if (mine.to <= mine.from) return null;
  if (at === 0) return [{ from: 0, to: mine.to }];
  return statement.to > 0 ? [statement, mine] : [mine];
}

/** «Qual das seguintes…», «Which of the following…», «Selecione a opção…». */
const asksToChoose =
  /(?<!\p{L})(?:qua(?:l|is) d[aeo]s?|which (?:of|one)|selecion\p{L}+|assinal\p{L}+|escolh\p{L}+|choose|select|opç\p{L}+|alternativas?)(?!\p{L})/iu;

/** «Associe cada…», «Complete o texto…», «para cada letra»: its letters are blanks or a column's rows, one question. */
const answeredTogether =
  /(?<!\p{L})(?:associe|complete|preencha|faça corresponder|para cada (?:letra|espaço)|cada letra corresponde|coluna i|match each|fill in)(?!\p{L})/iu;

/** Lettered lines that are the answers to choose from («a) 3 m/s»), not parts to solve: short, one line each, under a
 * statement that asks to choose. */
function areAnswerOptions(text: string, parts: readonly { label: string; location: number }[]): boolean {
  if (parts.length < 3 || parts.length > 5) return false;
  if (!parts.every((part, index) => part.label.replace(/[()]/gu, "") === "abcde"[index])) return false;
  const statement = text.slice(0, parts[0]!.location);
  // «Qual é a aceleração?» over four short lines asks to choose too.
  if (!asksToChoose.test(statement) && !(parts.length >= 4 && statement.trim().endsWith("?"))) return false;
  return parts.every((part, index) => {
    const body = text.slice(part.location, parts[index + 1]?.location ?? text.length).trim();
    return characterCount(body) <= 90 && !body.includes("\n") && !body.endsWith("?");
  });
}

function leadingLabel(text: string): string | null {
  const match = leadingLabelPattern.exec(text);
  if (!match) return null;
  for (const group of [1, 2, 3, 4]) if (match[group] !== undefined) return match[group]!;
  return null;
}

/** `ExamQuestion(screen:)`: its label (if it starts with one) and its text, which is also the whole group. */
export function examQuestionFromScreen(screen: ScreenQuestion): ExamQuestion {
  const text = normalizeText(screen.text);
  const top = leadingLabel(text) ?? "Q";
  // Its parts ("a)", "b)"…, or a group's numbered items «2.1.», «2.2.»), and the one under the pointer: that is the part
  // to work on, with the rest as context. Without the numbered items, MatA 2026 2.1 read from the screen kept the label
  // «2», and the model's part «2», the definition of f, was shown as its answer (Dinis, 2026-11-25).
  const atLineStarts = partLabels(text);
  const bare = (part: { label: string }) => part.label.replace(/[()]/gu, "");
  // The clicked part's letter: the app's own words under the pointer when they are one part, else as seen on the
  // picture. The letters inside the lines count when more parts are found there.
  const seen = lonePartLetter(normalizeText(screen.focus).trim()) ?? screen.clickedPart ?? null;
  const inline = seen !== null ? inlineParts(text) : [];
  const letters =
    inline.length > atLineStarts.length && inline.some((part) => bare(part) === seen) ? inline : atLineStarts;
  const lettered = areAnswerOptions(text, letters) ? [] : letters;
  const parts = lettered.length > 0 ? lettered : decimalItems(text, top);
  let label = top;
  if (parts.length > 0 && !(parts === lettered && answeredTogether.test(text))) {
    // Where the click fell on the picture says it best: the app's own focus can be the whole block, or nothing.
    const letter = parts === lettered && parts.length > 1 ? seen : null;
    const clicked = letter === null ? [] : parts.filter((part) => bare(part) === letter);
    const focus = normalizeText(screen.focus).trim();
    const at = focus === "" ? -1 : text.indexOf(Array.from(focus).slice(0, 60).join(""));
    if (clicked.length === 1) {
      label = clicked[0]!.label;
    } else if (at >= 0) {
      let found: { label: string } | undefined;
      for (const part of parts) if (part.location <= at) found = part;
      if (found) label = found.label;
    } else if (parts.length === 1 && parts !== lettered) {
      // One numbered item under its group's statement: that item is what was asked.
      label = parts[0]!.label;
    }
  }
  return {
    label,
    group: top,
    pageIndex: 0,
    labelBounds: { x: 0, y: 0, width: 0, height: 0 },
    bounds: screen.frame,
    text,
    groupText: text,
    groupLabels: parts.length === 0 ? [top] : parts.map((part) => part.label),
    groupBounds: null,
    startsOnPreviousPage: false,
    statementBounds: null,
    statementPageIndex: null,
  };
}

/** One line of `anywhere-log.jsonl`: which apps Alt-click could read. Only counts and app names; never the text. */
export function anywhereLogEntry(found: ScreenQuestion | null, frontApp: string, date: Date = new Date()): string {
  return (
    JSON.stringify({
      date: date.toISOString().replace(/\.\d{3}Z$/u, "Z"),
      app: found?.appName ?? frontApp,
      read: found !== null,
      method: found?.method ?? "",
      characters: found ? characterCount(found.text) : 0,
      hasImage: found?.hasImage ?? false,
    }) + "\n"
  );
}
