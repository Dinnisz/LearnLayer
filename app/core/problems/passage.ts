// Port of LearnLayer/Problems/Passage.swift @ ref 2026-11-04
// (`lines(of: PDFPage)` is `passageLinesOf` in core/pdf/passageLines.ts, against the pure page text, and
// produces the same `PassageLine`s.)

import type { AnswerParagraph, Evidence, Part } from "./problemSolution";

/** One printed line of a source text, with the exam's line number when the text is numbered in its margin. */
export interface PassageLine {
  number: number | null;
  text: string;
}

export interface Marker {
  offset: number;
  number: number;
}

/** A piece of the source shown: its lines flowed into one paragraph, with the exam's line numbers where its printed lines start. */
export interface PassageChunk {
  text: string;
  /** Character offsets where a numbered line (every fifth) starts, and its number. */
  markers: Marker[];
  /** Footnote references that were glued to a word, and where they belong. */
  footnotes: Marker[];
}

/** A quote the solver gave, found in the source: where it is in the passage shown. */
export interface LocatedEvidence {
  index: number;
  evidence: Evidence;
  /** Which piece of the passage, and the characters in its text. */
  chunk: number;
  range: { start: number; end: number };
}

/** What a text answer shows: the passage around its quotes, the quotes found in it, and the paragraphs of the answer. */
export interface EvidenceAnswer {
  chunks: PassageChunk[];
  located: LocatedEvidence[];
  paragraphs: AnswerParagraph[];
}

const isLetter = (character: string | undefined) => character !== undefined && /\p{L}/u.test(character);
const isNumber = (character: string | undefined) => character !== undefined && /\p{N}/u.test(character);
const isLowercase = (character: string | undefined) => character !== undefined && /\p{Ll}/u.test(character);
const count = (text: string) => Array.from(text).length;
/** Swift's `Character.isNewline`: LF, CR, VT, FF, NEL, LINE SEPARATOR, PARAGRAPH SEPARATOR. */
const newlineCodes = new Set([0x0a, 0x0b, 0x0c, 0x0d, 0x85, 0x2028, 0x2029]);
const isNewline = (character: string | undefined) =>
  character !== undefined && newlineCodes.has(character.codePointAt(0)!);

/**
 * A line without the footnote digits printed against a word ("obreiras5"), with where each belonged
 * (offsets in the returned text, counted in characters).
 */
export function splittingFootnotes(line: string): { text: string; notes: Marker[] } {
  const characters = Array.from(line);
  let text = "";
  let length = 0;
  let previous: string | undefined;
  const notes: Marker[] = [];
  let index = 0;
  while (index < characters.length) {
    const character = characters[index]!;
    if (isNumber(character) && isLetter(previous)) {
      let end = index;
      while (end < characters.length && isNumber(characters[end])) end += 1;
      const atEnd = end === characters.length || (!isLetter(characters[end]) && !isNumber(characters[end]));
      const number = Number(characters.slice(index, end).join(""));
      if (end - index <= 2 && atEnd && Number.isInteger(number)) {
        notes.push({ offset: length, number });
        index = end;
        continue;
      }
    }
    text += character;
    length += 1;
    previous = character;
    index += 1;
  }
  return { text, notes };
}

/** The lines as one paragraph: a word split at a line end joined again. */
export function passageChunk(lines: readonly PassageLine[]): PassageChunk {
  let text = "";
  const markers: Marker[] = [];
  const footnotes: Marker[] = [];
  for (const line of lines) {
    const { text: piece, notes } = splittingFootnotes(line.text.replace(/^[ \t]+|[ \t]+$/g, ""));
    if (piece === "") continue;
    if (text.endsWith("-") && isLowercase(Array.from(piece)[0])) {
      text = text.slice(0, -1);
    } else if (text !== "") {
      // As the exam prints it, one verse or line per line (`PassageChunk(lines:)` @ 5701363).
      text += "\n";
    }
    if (line.number !== null && line.number % 5 === 0) markers.push({ offset: count(text), number: line.number });
    const base = count(text);
    text += piece;
    footnotes.push(...notes.map((note) => ({ offset: base + note.offset, number: note.number })));
  }
  return { text, markers, footnotes };
}

/** Text with its letters' original positions: lowercase, line-end hyphens joined, quotation marks and brackets gone. */
function normalized(text: string): { chars: string[]; positions: number[] } {
  const characters = Array.from(text);
  const chars: string[] = [];
  const positions: number[] = [];
  let index = 0;
  while (index < characters.length) {
    const character = characters[index]!;
    // "desbo-\ncadamente" → "desbocadamente"
    if ((character === "-" || character === "‐") && isNewline(characters[index + 1])) {
      index += 2;
      continue;
    }
    if ("«»“”„\"'’‘[]…".includes(character)) {
      index += 1;
      continue;
    }
    let mapped = character.toLowerCase();
    if (/\s/u.test(character)) mapped = " ";
    if ("—–‐".includes(character)) mapped = "-";
    if (mapped === " " && (chars.length === 0 || chars[chars.length - 1] === " ")) {
      index += 1;
      continue;
    }
    chars.push(mapped);
    positions.push(index);
    index += 1;
  }
  return { chars, positions };
}

/**
 * Where `quote` is in `text` (character offsets), tolerant of line breaks, hyphenation, quotation marks and
 * spacing; null when it isn't there.
 */
export function locate(quote: string, text: string): { start: number; end: number } | null {
  const haystack = normalized(text);
  const needle = normalized(quote).chars;
  while (needle[needle.length - 1] === " ") needle.pop();
  while (needle[0] === " ") needle.shift();
  if (needle.length < 8 || haystack.chars.length < needle.length) return null;
  outer: for (let start = 0; start <= haystack.chars.length - needle.length; start += 1) {
    if (haystack.chars[start] !== needle[0]) continue;
    for (let offset = 1; offset < needle.length; offset += 1) {
      if (haystack.chars[start + offset] !== needle[offset]) continue outer;
    }
    return { start: haystack.positions[start]!, end: haystack.positions[start + needle.length - 1]! + 1 };
  }
  return null;
}

/** The characters of `text` in `range`, as `locate` counts them. */
export function charactersIn(text: string, range: { start: number; end: number }): string {
  return Array.from(text).slice(range.start, range.end).join("");
}

/**
 * The answer's quotes found in the source and the lines around them (a line of context either side, never the
 * whole page); null when no quote is found, so the plain answer is shown instead.
 */
export function evidenceAnswer(part: Part, source: readonly PassageLine[]): EvidenceAnswer | null {
  const evidence = part.evidence;
  if (!evidence || evidence.length === 0 || source.length === 0) return null;
  const joined = source.map((line) => line.text).join("\n");
  // Each line's first character in the joined text.
  const starts: number[] = [];
  let offset = 0;
  for (const line of source) {
    starts.push(offset);
    offset += count(line.text) + 1;
  }
  const lineAt = (character: number) => {
    let found = 0;
    starts.forEach((start, position) => {
      if (start <= character) found = position;
    });
    return found;
  };
  const found: [number, { start: number; end: number }][] = [];
  evidence.forEach((item, index) => {
    const range = locate(item.quote, joined);
    if (range) found.push([index, range]);
  });
  if (found.length === 0) return null;
  // Each quote's lines and one either side; nearby pieces merge, and a gap between distant ones is marked "…".
  const spans = found
    .map(([, range]): [number, number] => [
      Math.max(0, lineAt(range.start) - 1),
      Math.min(source.length - 1, lineAt(range.end - 1) + 1),
    ])
    .sort((a, b) => a[0] - b[0]);
  const merged: [number, number][] = [];
  for (const span of spans) {
    const last = merged[merged.length - 1];
    if (last && span[0] <= last[1] + 3) last[1] = Math.max(last[1], span[1]);
    else merged.push([span[0], span[1]]);
  }
  // Lines the exam numbers belong to the text; unnumbered ones next to them (a heading, the context above) don't.
  const chunks = merged.map(([from, to]) => {
    let lines = source.slice(from, to + 1);
    if (lines.some((line) => line.number !== null)) lines = lines.filter((line) => line.number !== null);
    return passageChunk(lines);
  });
  const located = found
    .flatMap(([index]): LocatedEvidence[] => {
      for (let number = 0; number < chunks.length; number += 1) {
        const range = locate(evidence[index]!.quote, chunks[number]!.text);
        if (range) return [{ index, evidence: evidence[index]!, chunk: number, range }];
      }
      return [];
    })
    .sort((a, b) => a.chunk - b.chunk || a.range.start - b.range.start);
  if (located.length === 0) return null;
  const paragraphs = part.paragraphs
    ? part.paragraphs.filter((paragraph) => paragraph.text !== "")
    : [{ text: part.answer.text, uses: located.map((item) => item.index) }];
  return { chunks, located, paragraphs };
}

/**
 * A line of the page around a text that is not part of it: a question or a part ("1.", "(a)", "[24 points]"), a
 * heading or title in capitals, the instruction to read it ("Read the poem … and answer the questions"), the exam's
 * header ("Name:", "Time allowed") or its end.
 */
export function isAroundPassage(line: string): boolean {
  const text = line.trim();
  if (text === "") return true;
  if (/^(\(?[a-z]\)|\d{1,2}[.)]|\d{1,2}\.\d|\[\s*\d+\s*(points?|pontos?|pts?)\s*\])(\s|$)/iu.test(text)) return true;
  if (/^(name|student|time allowed|total|nome|n\.?º|duração|end of|fim d)/iu.test(text)) return true;
  if (
    /\b(answer the questions?|responde (às|a) quest|responda (às|a) quest|read the (following|text|passage|poem|excerpt|extract)|lê o (texto|excerto|poema)|leia o (texto|excerto|poema))/iu.test(
      text,
    )
  )
    return true;
  const letters = Array.from(text).filter((character) => /\p{L}/u.test(character));
  return letters.length >= 3 && letters.every((character) => !/\p{Ll}/u.test(character));
}

/**
 * The text the quotes are in when the exam does not number its lines: the lines from the first quote to the last,
 * and those next to them up to the page's other things (the question, its parts, a heading), so the right column
 * shows the poem or the excerpt and not the whole page. All the lines when no quote is found.
 */
export function passageBlock(lines: readonly PassageLine[], evidence: readonly Evidence[]): PassageLine[] {
  // A quote is looked for in the text's own lines first: the poem's title in capitals repeats its first line.
  const masked = passageBlockAt(lines, evidence, (line) => (isAroundPassage(line.text) ? "" : line.text));
  return masked ?? passageBlockAt(lines, evidence, (line) => line.text) ?? [...lines];
}

function passageBlockAt(
  lines: readonly PassageLine[],
  evidence: readonly Evidence[],
  textOf: (line: PassageLine) => string,
): PassageLine[] | null {
  const joined = lines.map(textOf).join("\n");
  const starts: number[] = [];
  let offset = 0;
  for (const line of lines) {
    starts.push(offset);
    offset += count(textOf(line)) + 1;
  }
  const lineAt = (character: number) => {
    let found = 0;
    starts.forEach((start, position) => {
      if (start <= character) found = position;
    });
    return found;
  };
  let from = Infinity;
  let to = -1;
  for (const item of evidence) {
    const range = locate(item.quote, joined);
    if (!range) continue;
    from = Math.min(from, lineAt(range.start));
    to = Math.max(to, lineAt(range.end - 1));
  }
  if (to < 0) return null;
  while (from > 0 && !isAroundPassage(lines[from - 1]!.text)) from -= 1;
  while (to < lines.length - 1 && !isAroundPassage(lines[to + 1]!.text)) to += 1;
  return lines.slice(from, to + 1);
}

/** The whole source with the answer's quotes found in it: the text of the right column on a text answer's stage. */
export interface FullPassage {
  chunk: PassageChunk;
  /** Each quote found letter for letter (others are never shown), by its index in the answer's evidence. */
  quotes: { index: number; range: { start: number; end: number } }[];
}

/**
 * The source as the exam prints it (its numbered lines when it numbers them, a line per line), and where each of the
 * answer's quotes is in it; null with no quote found, so the stage keeps the pieces around the quotes instead.
 */
export function fullPassage(part: Part, source: readonly PassageLine[]): FullPassage | null {
  const evidence = part.evidence;
  if (!evidence || evidence.length === 0) return null;
  const lines = source.filter((line) => line.text.trim() !== "");
  const numbered = lines.filter((line) => line.number !== null);
  const chunk = passageChunk(numbered.length === 0 ? passageBlock(lines, evidence) : numbered);
  if (chunk.text === "") return null;
  const quotes = evidence
    .map((item, index) => ({ index, range: locate(item.quote, chunk.text) }))
    .filter((item): item is FullPassage["quotes"][number] => item.range !== null)
    .sort((a, b) => a.range.start - b.range.start);
  return quotes.length === 0 ? null : { chunk, quotes };
}
