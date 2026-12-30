// Port of LearnLayer/Problems/PDFFigureSource.swift (placing a page from lines read on screen) and
// LearnLayer/Anywhere/PDFQuestionRead.swift (the question under the click, from the PDF's own text) @ ref 2026-11-04.
//
// A question read from the PDF a window shows (Edge, Acrobat, SumatraPDF… when the file can be found), found from
// where the student clicked: the page is placed on the screen from the lines read on a picture of the window, the
// click becomes a point on the page, and the question there comes from the PDF's text layer. The Mac then redraws its
// figures from the page's paths (`VectorPage`); on Windows that comes with the figures (phase 6), and until then the
// stage crops the figure from the PDF's own rendering, as the reader does — never from the screen.

import { characterAt, linesOf, Rects, selectionBounds, selectionIn, type PageText, type Rect } from "../pdf/page";
import { headingBounds, questionsOn, type ExamQuestion } from "../problems/questionDetector";
import { negatedRelations, normalizeText } from "../problems/textNormalizer";
import type { PassageLine } from "../problems/passage";
import { passageLinesOf } from "../pdf/passageLines";
import { isPageFooter } from "../pdf/pageFurniture";
import { characterCount } from "./questionBand";
import type { LocatorLine } from "./questionRegion";

/** Lower case and without accents, as `.diacriticInsensitive` with `lowercased()` (spaces and marks kept). */
const folded = (text: string) => text.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase();

/** Where two rectangles overlap; null when they don't (`CGRect.intersection` is null then). */
function intersection(a: Rect, b: Rect): Rect | null {
  const x = Math.max(a.x, b.x);
  const y = Math.max(a.y, b.y);
  const right = Math.min(a.x + a.width, b.x + b.width);
  const top = Math.min(a.y + a.height, b.y + b.height);
  return right < x || top < y ? null : { x, y, width: right - x, height: top - y };
}

/** The text of the characters whose boxes touch `rect` (PDFKit's `selection(for:)` of a small rectangle). */
function charactersTouching(page: PageText, rect: Rect): string {
  let text = "";
  page.boxes.forEach((box, index) => {
    if (
      box &&
      box.x < rect.x + rect.width &&
      rect.x < box.x + box.width &&
      box.y < rect.y + rect.height &&
      rect.y < box.y + box.height
    )
      text += characterAt(page.text, index);
  });
  return text;
}

/** Per page: its part labels and its lines' boxes, read once (`pageLines`, `partLabelBoxes`). */
const partLabelCache = new WeakMap<PageText, Rect[]>();
const lineCache = new WeakMap<PageText, Rect[]>();

const { minX, maxX, minY, maxY, midY } = Rects;

/** Where a page sits on screen: page = scale · (x, −y) + (tx, ty), screen points global with a top-left origin. */
export interface Placement {
  page: PageText;
  /** Page points per screen point. */
  pageUnitsPerPoint: number;
  tx: number;
  ty: number;
  /** RMS distance between where the lines are and where the fit puts them, in page points. */
  residual: number;
  anchors: number;
}

export const Placements = {
  /** Screen (global, top-left) → page (y up). */
  toPage(placement: Placement, point: { x: number; y: number }) {
    const s = placement.pageUnitsPerPoint;
    return { x: s * point.x + placement.tx, y: -s * point.y + placement.ty };
  },
  /** Page (y up) → screen. */
  toScreen(placement: Placement, rect: Rect): Rect {
    const s = placement.pageUnitsPerPoint;
    return {
      x: (rect.x - placement.tx) / s,
      y: (placement.ty - maxY(rect)) / s,
      width: rect.width / s,
      height: rect.height / s,
    };
  },
};

/** Letters and digits only, accents and case gone: what a rough reading and the page's text have in common. */
export function fold(text: string): string {
  return text
    .normalize("NFD")
    .replace(/\p{M}/gu, "")
    .toLowerCase()
    .replace(/[^a-z0-9]/gu, "");
}

/** 1 for equal strings, 0 for nothing alike: one minus the edit distance over the longer length. */
export function similarity(a: string, b: string): number {
  if (a.length === 0 || b.length === 0) return 0;
  // A line far shorter or longer than the other is not it.
  if (Math.min(a.length, b.length) / Math.max(a.length, b.length) < 0.6) return 0;
  let previous = Array.from({ length: b.length + 1 }, (_, index) => index);
  for (let i = 1; i <= a.length; i += 1) {
    const row = [i, ...new Array<number>(b.length).fill(0)];
    for (let j = 1; j <= b.length; j += 1) {
      row[j] = Math.min(previous[j]! + 1, row[j - 1]! + 1, previous[j - 1]! + (a[i - 1] === b[j - 1] ? 0 : 1));
    }
    previous = row;
  }
  return 1 - previous[b.length]! / Math.max(a.length, b.length);
}

/** Below this a line is nothing like another: never the best match (>= 0.72) nor close enough to it (0.08) to make it
 * ambiguous, so its exact score is not worked out. */
const scoreFloor = 0.64;

/** A folded line ready to compare: its characters' codes, and how many of each letter and digit it has. */
export class LineKey {
  readonly codes: number[];
  readonly counts: Int16Array;
  constructor(key: string) {
    this.codes = Array.from(key, (character) => character.charCodeAt(0));
    this.counts = LineKey.counts(this.codes);
  }

  static counts(codes: readonly number[]): Int16Array {
    const counts = new Int16Array(37);
    for (const code of codes) {
      if (code >= 48 && code <= 57) counts[code - 48]! += 1;
      else if (code >= 97 && code <= 122) counts[code - 87]! += 1;
      else if (code >= 65 && code <= 90) counts[code - 55]! += 1;
      else counts[36]! += 1;
    }
    return counts;
  }
}

/** The edit distance, or null once every way through is past `limit`. */
function boundedDistance(a: readonly number[], b: readonly number[], limit: number): number | null {
  const width = b.length + 1;
  let last = Array.from({ length: width }, (_, index) => index);
  let current = new Array<number>(width).fill(0);
  for (let i = 1; i <= a.length; i++) {
    current[0] = i;
    let smallest = i;
    const ai = a[i - 1];
    for (let j = 1; j < width; j++) {
      const substitution = last[j - 1]! + (ai === b[j - 1] ? 0 : 1);
      const value = Math.min(substitution, Math.min(last[j]!, current[j - 1]!) + 1);
      current[j] = value;
      if (value < smallest) smallest = value;
    }
    if (smallest > limit) return null;
    [last, current] = [current, last];
  }
  return last[b.length]! <= limit ? last[b.length]! : null;
}

/** `similarity`, but 0 for anything under `scoreFloor`, found without the whole edit distance: lines whose letters
 * alone differ by more than allowed are set aside at once, and the distance stops once it is too far. */
export function boundedSimilarity(
  x: readonly number[],
  y: readonly number[],
  keyCounts: Int16Array,
  otherCounts: Int16Array | null,
): number {
  if (x.length === 0 || y.length === 0) return 0;
  const longer = Math.max(x.length, y.length);
  if (Math.min(x.length, y.length) / longer < 0.6) return 0;
  const allowed = Math.trunc((1 - scoreFloor) * longer);
  // Each edit changes the letter counts by at most one up and one down: the larger side is a lower bound.
  const other = otherCounts ?? LineKey.counts(y);
  let more = 0;
  let fewer = 0;
  for (let index = 0; index < 37; index++) {
    const difference = keyCounts[index]! - other[index]!;
    if (difference > 0) more += difference;
    else fewer -= difference;
  }
  if (Math.max(more, fewer) > allowed) return 0;
  const distance = boundedDistance(x, y, allowed);
  if (distance === null) return 0;
  const score = 1 - distance / longer;
  return score >= scoreFloor ? score : 0;
}

/** Which part of a page line a line read on the screen is. */
export type LineEdge = "whole" | "start" | "end";

interface Best {
  index: number;
  score: number;
  second: number;
}

/**
 * The page line (by index in `keys`) that the folded line `key` read on the screen is, and which part of it. Alike
 * enough, and clearly more than the next line (a repeated line is no anchor). A line the page has whole may come in
 * pieces from the screen's reading, each too short for it: when nothing matches whole, a piece is matched to the
 * start or the end of a page line, by the same measures. A sparse page (two questions, four lines) has its third
 * anchor so (`PDFFigureSource.lineMatch` @ 5701363).
 */
export function lineMatch(
  key: string | LineKey,
  keys: readonly (string | LineKey)[],
): { index: number; edge: LineEdge } | null {
  const own = typeof key === "string" ? new LineKey(key) : key;
  const others = keys.map((other) => (typeof other === "string" ? new LineKey(other) : other));
  const best = (score: (candidate: LineKey) => number): Best | null => {
    let found: Best | null = null;
    let second = 0;
    others.forEach((candidate, index) => {
      const value = score(candidate);
      if (value > (found?.score ?? 0)) {
        second = found?.score ?? 0;
        found = { index, score: value, second: 0 };
      } else if (value > second) second = value;
    });
    const top = found as Best | null;
    return top ? { ...top, second } : null;
  };
  const accepted = (found: Best | null) =>
    found && found.score >= 0.72 && found.score - found.second >= 0.08 ? found.index : null;
  const whole = accepted(
    best((candidate) => boundedSimilarity(own.codes, candidate.codes, own.counts, candidate.counts)),
  );
  if (whole !== null) return { index: whole, edge: "whole" };
  if (own.codes.length < 12) return null;
  const piece = (candidate: LineKey, edge: "start" | "end") => {
    if (candidate.codes.length <= own.codes.length) return 0;
    const part =
      edge === "start"
        ? candidate.codes.slice(0, own.codes.length)
        : candidate.codes.slice(candidate.codes.length - own.codes.length);
    return boundedSimilarity(own.codes, part, own.counts, null);
  };
  const start = best((candidate) => piece(candidate, "start"));
  const end = best((candidate) => piece(candidate, "end"));
  if ((start?.score ?? 0) >= (end?.score ?? 0)) {
    const index = accepted(start);
    return index === null ? null : { index, edge: "start" };
  }
  const index = accepted(end);
  return index === null ? null : { index, edge: "end" };
}

const pageLineCache = new WeakMap<PageText, { key: string; rect: Rect; match: LineKey }[]>();

/** The text lines of a page, each with its box, its letters and digits alone, and those ready to compare. */
function pageLines(page: PageText): { key: string; rect: Rect; match: LineKey }[] {
  const cached = pageLineCache.get(page);
  if (cached) return cached;
  const found = linesOf(page, 0, page.text.length)
    .map((line) => ({ key: fold(line.text), rect: line.bounds }))
    .filter((line) => line.key.length >= 10 && line.rect.width > 8)
    .map((line) => ({ ...line, match: new LineKey(line.key) }));
  pageLineCache.set(page, found);
  return found;
}

/** The page placed by the last click, searched first on the next. */
let lastPlacedPage: PageText | null = null;

type Anchor = { screen: { x: number; y: number }; page: { x: number; y: number } };

/** Least squares for page = scale · (x, −y) + offset, dropping the worst line while it sits far off. */
export function fit(
  anchors: readonly Anchor[],
): { scale: number; tx: number; ty: number; residual: number; used: number } | null {
  const set = [...anchors];
  while (set.length >= 2) {
    const n = set.length;
    const sx = set.reduce((sum, a) => sum + a.screen.x, 0) / n;
    const sy = set.reduce((sum, a) => sum + a.screen.y, 0) / n;
    const px = set.reduce((sum, a) => sum + a.page.x, 0) / n;
    const py = set.reduce((sum, a) => sum + a.page.y, 0) / n;
    let numerator = 0;
    let denominator = 0;
    for (const a of set) {
      const dx = a.screen.x - sx;
      const dy = a.screen.y - sy;
      numerator += dx * (a.page.x - px) - dy * (a.page.y - py);
      denominator += dx * dx + dy * dy;
    }
    if (denominator <= 1) return null;
    const scale = numerator / denominator;
    if (!(scale > 0.2 && scale < 5)) return null;
    const tx = px - scale * sx;
    const ty = py + scale * sy;
    const errors = set.map((a) => Math.hypot(scale * a.screen.x + tx - a.page.x, -scale * a.screen.y + ty - a.page.y));
    const rms = Math.sqrt(errors.reduce((sum, error) => sum + error * error, 0) / n);
    if (rms <= 4) return { scale, tx, ty, residual: rms, used: n };
    if (set.length <= 2) return null;
    let worst = 0;
    errors.forEach((error, index) => {
      if (error > errors[worst]!) worst = index;
    });
    set.splice(worst, 1);
  }
  return null;
}

/**
 * The page of the document that holds most of `lines`, and the straight scaling that puts them where they are in it.
 * A reading of a screen is rough (accents dropped, a letter wrong, a line cut short), so a line is matched to the
 * page's line it most resembles, and the pairs that don't agree on one scaling are dropped.
 */
export function placeLines(
  lines: readonly LocatorLine[],
  pages: readonly PageText[],
  only: readonly number[] | null = null,
): Placement | null {
  const seen = lines
    .map((line) => ({ line, key: new LineKey(fold(line.text)) }))
    .filter((item) => item.key.codes.length >= 10);
  if (seen.length < 3) return null;
  // The page placed last is tried first: a page most of whose lines are on the screen is the one, and the others are
  // not searched. `only`: the only pages tried (a spread's other page), in order.
  const last = lastPlacedPage;
  const order = only
    ? only
        .map((index) => pages.find((page) => page.index === index))
        .filter((page): page is PageText => page !== undefined)
    : last && pages.includes(last)
      ? [last, ...pages.filter((page) => page !== last)]
      : [...pages];
  const enough = Math.max(4, Math.ceil(seen.length * 0.6));
  let best: { page: PageText; anchors: Anchor[] } | null = null;
  for (const page of order) {
    const candidates = pageLines(page);
    if (candidates.length < 3) continue;
    const keys = candidates.map((candidate) => candidate.match);
    const anchors: Anchor[] = [];
    for (const { line, key } of seen) {
      const match = lineMatch(key, keys);
      if (!match) continue;
      const rect = candidates[match.index]!.rect;
      // A line read whole or as its start is pinned by its left edge; its end, by its right edge.
      anchors.push(
        match.edge === "end"
          ? { screen: { x: maxX(line.rect), y: midY(line.rect) }, page: { x: maxX(rect), y: midY(rect) } }
          : { screen: { x: minX(line.rect), y: midY(line.rect) }, page: { x: minX(rect), y: midY(rect) } },
      );
    }
    if (anchors.length > (best?.anchors.length ?? 2)) best = { page, anchors };
    if (anchors.length >= enough) break;
  }
  if (!best || best.anchors.length < 3) return null;
  lastPlacedPage = best.page;
  const found = fit(best.anchors);
  if (!found || found.used < 3) return null;
  return {
    page: best.page,
    pageUnitsPerPoint: found.scale,
    tx: found.tx,
    ty: found.ty,
    residual: found.residual,
    anchors: found.used,
  };
}

/**
 * `page` placed beside `placement`'s page from geometry alone: a spread shows its two pages at one scale, side by side
 * with their tops level. At a small zoom the screen's reading of the other page is too rough to match by text, but
 * each line still sits at its page line's height and starts at its left edge: the lines are paired by height, and the
 * left edges that agree give where the page starts. Null when fewer than three agree (`placeBeside` @ 5701363).
 */
export function placeBeside(lines: readonly LocatorLine[], placement: Placement, page: PageText): Placement | null {
  const scale = placement.pageUnitsPerPoint;
  const ty = placement.ty + (maxY(page.mediaBox) - maxY(placement.page.mediaBox));
  const rects = pageLines(page).map((line) => line.rect);
  if (rects.length < 3) return null;
  const offsets: number[] = [];
  for (const line of lines) {
    if (line.rect.width <= 20) continue;
    const y = -scale * midY(line.rect) + ty;
    const near = rects.filter((rect) => Math.abs(midY(rect) - y) <= Math.max(2, rect.height * 0.5));
    if (near.length !== 1) continue;
    offsets.push(minX(near[0]!) - scale * minX(line.rect));
  }
  if (offsets.length < 3) return null;
  offsets.sort((a, b) => a - b);
  // The largest group within 4 page units of each other: the lines read from their start.
  let group: number[] = [];
  let low = 0;
  for (let high = 0; high < offsets.length; high++) {
    while (offsets[high]! - offsets[low]! > 4) low += 1;
    if (high - low + 1 > group.length) group = offsets.slice(low, high + 1);
  }
  if (group.length < 3 || group.length < offsets.length * 0.4) return null;
  const tx = group[Math.trunc(group.length / 2)]!;
  const residual = group.reduce((sum, offset) => sum + Math.abs(offset - tx), 0) / group.length;
  return { page, pageUnitsPerPoint: scale, tx, ty, residual, anchors: group.length };
}

export interface PDFQuestionRead {
  /** The question as the PDF's text layer has it, its area as `bounds`. */
  exam: ExamQuestion;
  page: PageText;
  placement: Placement;
  /** The question's area on the page (PDF points). */
  area: Rect;
  /** What the question is shown and read from, top to bottom: the part's statement above it, then the part. */
  regions: Rect[];
  /** Where the question is on screen (global, top-left). */
  screenFrame: Rect;
  /** What the page prints before the question: the excerpt a reading question is about. */
  supportText: string | null;
}

export const PDFQuestionReading = {
  /** The question at `point` (global, top-left) of a window showing `pages`, from the lines read on a picture of it.
   * Null when the page can't be placed or the point is not in a question. */
  read(
    lines: readonly LocatorLine[],
    point: { x: number; y: number },
    pages: readonly PageText[],
  ): PDFQuestionRead | null {
    let placement = placeLines(lines, pages);
    if (!placement || placement.residual > 4) return null;
    let click = Placements.toPage(placement, point);
    // Two pages side by side (or a scroll with the next page in view): most lines placed the other page, and the
    // click is off it. The lines that are not on that page place the one under the click.
    if (!Rects.contains(placement.page.mediaBox, click)) {
      const other = PDFQuestionReading.placeOtherPage(lines, placement, point, pages);
      if (other) {
        placement = other;
        click = Placements.toPage(other, point);
      }
    }
    const page = placement.page;
    if (!Rects.contains(page.mediaBox, click)) return null;
    const question = PDFQuestionReading.question(click, page);
    return question ? PDFQuestionReading.make(question, page, placement) : null;
  },

  /** The page under `point` when `placement` placed another one shown beside or above it: placed from the lines that
   * lie off `placement`'s page, on the click's side of it. Null when they don't place a page holding the point
   * (`placeOtherPage` @ 5701363). */
  placeOtherPage(
    lines: readonly LocatorLine[],
    placement: Placement,
    point: { x: number; y: number },
    pages: readonly PageText[],
  ): Placement | null {
    const shown = Placements.toScreen(placement, placement.page.mediaBox);
    const toRight = point.x > maxX(shown);
    const toLeft = point.x < minX(shown);
    const below = point.y > maxY(shown);
    const above = point.y < minY(shown);
    const off = lines.filter((line) => {
      const mid = { x: line.rect.x + line.rect.width / 2, y: midY(line.rect) };
      return (
        (toRight && mid.x > maxX(shown)) ||
        (toLeft && mid.x < minX(shown)) ||
        (below && mid.y > maxY(shown)) ||
        (above && mid.y < minY(shown))
      );
    });
    if (off.length < 3) return null;
    // The page beside it first (the next one to the right or below): a spread's other page, at once.
    const index = placement.page.index;
    const neighbours = toRight || below ? [index + 1, index - 1] : [index - 1, index + 1];
    const holdsPoint = (other: Placement) =>
      other.residual <= 4 &&
      other.page !== placement.page &&
      Rects.contains(other.page.mediaBox, Placements.toPage(other, point));
    const byText = placeLines(off, pages, neighbours) ?? placeLines(off, pages);
    if (byText && holdsPoint(byText)) return byText;
    // Read too roughly to match by text (a spread at a small zoom): the page beside it, level with it.
    if (!toRight && !toLeft) return null;
    const beside = pages.find((page) => page.index === (toRight ? index + 1 : index - 1));
    const level = beside ? placeBeside(off, placement, beside) : null;
    return level && holdsPoint(level) ? level : null;
  },

  /**
   * The question the page point is in: the nearest label above it whose area (down to the next label of its column)
   * holds the point. In a grid of parts (CDI sheet 1(a)–(q), two columns), the part whose own row holds the point and
   * whose words are under it or nearest it on that row: the gap between the columns goes to the nearer column, a
   * point past the end of a line to that line's part, never the part above, under or across
   * (`PDFQuestionRead.question(at:on:)` @ 5701363).
   */
  question(point: { x: number; y: number }, page: PageText): ExamQuestion | null {
    const found = PDFQuestionReading.questionAt(point, page);
    return found ? (PDFQuestionReading.inlineFirstPart(found, point, page) ?? found) : null;
  },

  /**
   * The first part printed on its group's own line («(1) (a) Determine e^{At} …», then «(b)» under it), clicked above
   * the second part: that part alone, not the group with the others. The detector keeps «1» and «1(b)», never «1(a)»,
   * and a click on (a) opened (a) and (b) together (review of 2026-11-23, the ODE test, CDI3 2025/26). Null for any
   * other question.
   */
  inlineFirstPart(found: ExamQuestion, point: { x: number; y: number }, page: PageText): ExamQuestion | null {
    const all = questionsOn(page);
    if (!PDFQuestionReading.isGroupStem(found, all)) return null;
    const inline = /^\s*\(?\s*\d+\s*[.)]?\s*\(?\s*([a-z])\s*\)/u.exec(found.text);
    if (!inline) return null;
    const parts = all.filter((other) => other.group === found.group && other.label !== found.label);
    const typical = PDFQuestionReading.typicalLabelHeight(all);
    const firstBelow = parts
      .map((part) => maxY(PDFQuestionReading.lineBox(part.labelBounds, typical)))
      .reduce((highest, y) => Math.max(highest, y), -Infinity);
    // Over the next part's line (its maths rising over it counts as its).
    if (!(point.y > firstBelow + 2)) return null;
    const label = `${found.label}(${inline[1]})`;
    if (parts.some((part) => part.label === label)) return null;
    return { ...found, label, statementBounds: null, statementPageIndex: null };
  },

  /**
   * The question whose label line `point` lies just over, in the blank between that line and the text above it: in the
   * half of the blank nearer the label, and over the label's own column. A click aimed at the first line of «2.1.»,
   * a little high, landed in the white under «Resolva os itens…» and opened the group's statement, or, with no
   * question there, a reading of the screen with 2.1 and 2.2 run together (live test on the Mac, 2026-11-23, MatA 2026
   * p. 3). Null when the point is on a line, or nearer the text above.
   */
  inGapOver(
    point: { x: number; y: number },
    all: readonly ExamQuestion[],
    page: PageText,
    typical: number,
  ): ExamQuestion | null {
    const lines = PDFQuestionReading.pageLines(page);
    if (lines.some((line) => Rects.contains(Rects.inset(line, -1, -1), point))) return null;
    for (const question of all) {
      const label = PDFQuestionReading.lineBox(question.labelBounds, typical);
      if (point.y <= maxY(label) || point.x < minX(label) - 4) continue;
      // The text above the label: the lowest line over it that shares the question's columns.
      const right = Math.max(maxX(question.bounds), maxX(label) + 200);
      const above = lines.filter(
        (line) => minY(line) >= maxY(label) - 1 && maxX(line) > minX(label) - 4 && minX(line) < right,
      );
      if (above.length === 0) continue;
      const gapTop = Math.min(...above.map(minY));
      // Only a real blank (more than the leading of a paragraph's lines), and only its half nearer the label. A taller
      // blank may hold the figure of the question above, which a click on it means.
      const gap = gapTop - maxY(label);
      if (gap < typical * 0.8 || gap > typical * 4) continue;
      if (point.y < (maxY(label) + gapTop) / 2) return question;
    }
    return null;
  },

  /**
   * The group of `question` has no statement of its own: its number and its first part's label start the same line
   * («(1) (a) (7,0 val.) Determine …»), with nothing between them.
   */
  groupHasNoStatement(question: ExamQuestion, all: readonly ExamQuestion[]): boolean {
    if (question.label === question.group) return false;
    const group = all.find((other) => other.label === question.group);
    return group !== undefined && /^\s*\(?\s*\d+\s*[.)]?\s*\(?\s*[a-z]\s*\)/u.test(group.text);
  },

  questionAt(point: { x: number; y: number }, page: PageText): ExamQuestion | null {
    const all = questionsOn(page);
    const typical = PDFQuestionReading.typicalLabelHeight(all);
    // A click in the leading just above a label's line (aimed at that line, a few points high) is on that line, not
    // at the end of the question above it (live test 2026-11-21: a click 3 pt over «2.2.» opened 2.1). Above is up the
    // page (y grows upwards), and never on the words of the line above: the rule once looked under the label, so the
    // top of the next line's letters opened the part above it (Dinis, 2026-12-07, Chemistry test 2: (b) opened (a)).
    const textLines = PDFQuestionReading.pageLines(page);
    const onWords = textLines.some((line) => Rects.contains(Rects.inset(line, -1, -1), point));
    const snapped = onWords
      ? undefined
      : all.find((question) => {
          const above = point.y - maxY(question.labelBounds);
          return above > 0 && above <= typical * 0.6 && point.x >= minX(question.labelBounds) - 4;
        });
    const gapped = snapped ? null : PDFQuestionReading.inGapOver(point, all, page, typical);
    const click = snapped
      ? { x: point.x, y: midY(snapped.labelBounds) }
      : gapped
        ? { x: point.x, y: midY(gapped.labelBounds) }
        : point;
    const headings = headingBounds(page);
    const partLabels = PDFQuestionReading.partLabelBoxes(page).map((box) => PDFQuestionReading.lineBox(box, typical));
    const areas = all.map((question) => ({
      question,
      area: PDFQuestionReading.questionArea(question, all, headings, page),
      grid:
        question.label !== question.group &&
        !PDFQuestionReading.isGroupStem(question, all) &&
        PDFQuestionReading.isInGrid(PDFQuestionReading.lineBox(question.labelBounds, typical), typical, partLabels),
    }));
    const nearby = areas.filter((item) => Rects.contains(Rects.inset(item.area, -60, -4), click));
    if (nearby.some((item) => item.grid)) {
      const parts = nearby.filter(
        (item) => item.grid && click.y >= minY(item.area) - 4 && click.y <= maxY(item.area) + 4,
      );
      const lines = PDFQuestionReading.pageLines(page);
      // A part whose box holds the point first; among those (or, with none, among the rows beside it), the one whose
      // words are nearest. Its box, for a click, ends halfway between its words and the next part beside it.
      const scored = parts.map((item) => {
        const label = PDFQuestionReading.lineBox(item.question.labelBounds, typical);
        const joined = lines
          .filter((line) => Rects.contains(item.area, { x: Rects.midX(line), y: midY(line) }))
          .reduce<Rect>((all, line) => Rects.union(all, line)!, label);
        const words = intersection(joined, item.area);
        const box = { ...item.area };
        const beside = partLabels.filter(
          (other) => minX(other) > maxX(label) + 40 && Math.abs(midY(other) - midY(label)) < typical * 2.5,
        );
        const next = beside.length > 0 ? Math.min(...beside.map(minX)) : null;
        if (words && next !== null && maxX(words) < next)
          box.width = Math.min(box.width, Math.max(maxX(words) + 4, (maxX(words) + next) / 2) - minX(box));
        return {
          question: item.question,
          inside: Rects.contains(box, click),
          distance: words ? PDFQuestionReading.distance(click, words) : Infinity,
        };
      });
      const best = scored.reduce<(typeof scored)[number] | null>((found, item) => {
        if (!found) return item;
        if (item.inside !== found.inside) return item.inside ? item : found;
        return item.distance < found.distance ? item : found;
      }, null);
      if (best) return best.question;
    }
    // The smallest area holding the point (a part rather than the statement over it); else the nearest one beside it.
    const holding = areas.filter((item) => Rects.contains(item.area, click));
    if (holding.length > 0)
      return holding.reduce((a, b) => (b.area.width * b.area.height < a.area.width * a.area.height ? b : a)).question;
    const beside = areas.filter(
      (item) => Rects.contains(Rects.inset(item.area, -20, 0), click) && maxY(item.question.labelBounds) >= click.y - 2,
    );
    if (beside.length === 0) return null;
    return beside.reduce((a, b) =>
      PDFQuestionReading.distance(click, b.area) < PDFQuestionReading.distance(click, a.area) ? b : a,
    ).question;
  },

  /** How far `point` is from `rect` (0 inside it). */
  distance(point: { x: number; y: number }, rect: Rect): number {
    const dx = Math.max(minX(rect) - point.x, 0, point.x - maxX(rect));
    const dy = Math.max(minY(rect) - point.y, 0, point.y - maxY(rect));
    return Math.hypot(dx, dy);
  },

  /**
   * Where a question is on the page: from just under its label to just above the next label of its column (or where
   * its own text ends), across the column. A group heading printed below the label in its column ends the area too.
   * With the page: a group's statement clicked with its parts under it is the whole group; the last question ends
   * where the paper does; a part of a grid is its own row (`PDFQuestionRead.questionArea` @ 5701363).
   */
  questionArea(
    question: ExamQuestion,
    all: readonly ExamQuestion[],
    headings: readonly Rect[] = [],
    page: PageText | null = null,
  ): Rect {
    const typical = PDFQuestionReading.typicalLabelHeight(all);
    const lineBox = (box: Rect) => PDFQuestionReading.lineBox(box, typical);
    const label = lineBox(question.labelBounds);
    let top = maxY(label) + 3;
    // A group's statement clicked with its parts under it: the whole group, down to the next question.
    const wholeGroup = PDFQuestionReading.isGroupStem(question, all);
    const column = all.filter(
      (other) =>
        Math.abs(minX(other.labelBounds) - minX(label)) < 60 &&
        midY(lineBox(other.labelBounds)) < midY(label) - 2 &&
        !(wholeGroup && other.group === question.group),
    );
    const groupTops = all.filter((other) => other.group === question.group).map((other) => minY(other.bounds));
    const ownEnd = wholeGroup && groupTops.length > 0 ? Math.min(...groupTops) : minY(question.bounds);
    let bottom = column.length > 0 ? Math.max(...column.map((other) => maxY(lineBox(other.labelBounds)) + 2)) : ownEnd;
    // The last question of its column goes on through the lines right under its block: the options «(6)», «(7)» of a
    // matching item's column B ran past the end of column A, and were left out (review of 2026-11-23, B21).
    if (column.length === 0 && page) bottom = PDFQuestionReading.continuedDown(page, question, bottom, typical);
    if (column.length === 0 && page) bottom = PDFQuestionReading.belowDrawnOptions(page, question, bottom);
    // The last question ends where the paper does ("FIM", "COTAÇÕES"), not at the marking table under it.
    const end = page ? PDFQuestionReading.endMarkTop(page, top) : null;
    if (end !== null && end > bottom) bottom = end + 2;
    // A worksheet's printed solution under the question («Solução do problema 3.2.9») is not part of it: it gave the
    // answers away in the crop and in the text sent to the model (Mac report B, EO sheet).
    const solution = page ? PDFQuestionReading.solutionMarkTop(page, top) : null;
    if (solution !== null && solution > bottom) bottom = solution + 2;
    const sameColumn = all.filter((other) => Math.abs(minX(other.labelBounds) - minX(label)) < 60);
    let right = Math.max(
      maxX(question.bounds),
      sameColumn.length ? Math.max(...sameColumn.map((o) => maxX(o.bounds))) : 0,
    );
    for (const heading of headings) {
      if (
        maxY(heading) < minY(label) &&
        maxY(heading) > bottom &&
        maxX(heading) > minX(label) - 6 &&
        minX(heading) < right
      ) {
        bottom = maxY(heading) + 1;
      }
    }
    const floor = Math.min(bottom, top - 10);
    if (wholeGroup) {
      const groupRights = all.filter((other) => other.group === question.group).map((other) => maxX(other.bounds));
      right = Math.max(right, ...groupRights);
    } else {
      // Parts set in a grid ("(a) … (d) … (g)"): the part ends where the next one on its rows begins.
      const besideIt = all.filter((other) => {
        const box = lineBox(other.labelBounds);
        return minX(box) > maxX(label) + 20 && midY(box) < top && midY(box) > floor;
      });
      if (besideIt.length > 0)
        right = Math.min(right, Math.min(...besideIt.map((other) => minX(other.labelBounds))) - 4);
    }
    const left = minX(label) - 6;
    // Never above the bottom of the question's own line: the next label of the column can have its box stretched up
    // into this line by a tall bracket beside it («(g) ln(arccos(1/√x))» under «(f) (e^{2x} + …)^8»).
    let bottomEdge = Math.min(floor, minY(label) - 1);
    const band =
      !wholeGroup && question.label !== question.group && page
        ? PDFQuestionReading.gridRowBand(label, typical, left, right, all, page)
        : null;
    if (band) {
      // A part in a grid of formulas (CDI sheet 1(a)–(q)): its own row, from the lines nearer its label than its
      // neighbours' (a fraction's numerator and denominator too).
      top = band.top;
      bottomEdge = band.bottom;
    } else if (!wholeGroup && question.label !== question.group && page) {
      // Part labels the detector did not keep (a TeX grid «a) … i)» in two columns, a «g)» it lost) still end the
      // part: the next one under it in its column, and the first one beside it on its rows.
      const others = PDFQuestionReading.partLabelBoxes(page).filter(
        (box) => Math.abs(midY(box) - midY(label)) > 2 || Math.abs(minX(box) - minX(label)) > 2,
      );
      const under = others
        .filter((box) => Math.abs(minX(box) - minX(label)) < 15 && midY(box) < minY(label) && midY(box) > bottomEdge)
        .map((box) => maxY(lineBox(box)) + 1);
      // A label stretched by a tall sign on its line («g) ∛x−1») reaches up into this one: never above this label's
      // own bottom, so the part's own line is never cut.
      if (under.length > 0)
        bottomEdge = Math.max(bottomEdge, Math.min(Math.max(...under), minY(question.labelBounds) - 1));
      // Beside it means on its label's row: «(a) (b) (c) (d)» over a table of options, or a blank «(a)» in its text,
      // lower down, are not the next part, and History A 2026 II.1 was cut to a sliver 62 pt wide (review of
      // 2026-11-23, B22).
      const next = others
        .filter(
          (box) =>
            minX(box) > maxX(label) + 40 &&
            minX(box) < right &&
            midY(box) < top &&
            midY(box) > bottomEdge &&
            Math.abs(midY(box) - midY(label)) <= typical,
        )
        .map(minX);
      if (next.length > 0) right = Math.min(right, Math.min(...next) - 4);
    }
    if (!band && page) bottomEdge = PDFQuestionReading.withoutFooterBelow(question, page, left, right, top, bottomEdge);
    if (!band && page) {
      const labels = sameColumn.map((other) => lineBox(other.labelBounds));
      top = PDFQuestionReading.withTallMathAbove(label, typical, page, left, right, top, labels);
      // The next question's own maths over its line (its vector's arrow) is its, not this one's last line.
      const next = column.reduce<ExamQuestion | null>(
        (nearest, other) => (!nearest || maxY(other.labelBounds) > maxY(nearest.labelBounds) ? other : nearest),
        null,
      );
      if (next) {
        const nextLabel = lineBox(next.labelBounds);
        const raised = PDFQuestionReading.withTallMathAbove(
          nextLabel,
          typical,
          page,
          left,
          right,
          maxY(nextLabel) + 3,
          labels,
        );
        if (raised > bottomEdge && raised < top) bottomEdge = raised;
      }
      bottomEdge = PDFQuestionReading.withoutStrayBelow(question, page, left, right, top, bottomEdge, typical);
      bottomEdge = PDFQuestionReading.aboveLoneNumber(question, page, left, right, bottomEdge);
    }
    return { x: left, y: bottomEdge, width: Math.max(right - left, 20), height: Math.max(top - bottomEdge, 10) };
  },

  /**
   * The bottom of a question's area above a question number printed alone on its line («13.», over a box that says
   * which of two items to answer): the next question starts there, though its label wasn't kept. MatA 2026 12's crop
   * took «13.» and its box (live test 2026-11-23).
   */
  aboveLoneNumber(question: ExamQuestion, page: PageText, left: number, right: number, bottom: number): number {
    const own = maxY(question.labelBounds);
    const lines = linesOf(page, 0, page.text.length).filter((line) => line.text.trim() !== "");
    // «classe C¹.»: the exponent and the full stop, a piece of the line it is printed on. It cut 1(a) in half.
    const endsAWord = (line: { bounds: Rect }) =>
      lines.some(
        (other) =>
          other !== line &&
          minX(other.bounds) < minX(line.bounds) &&
          Math.abs(maxX(other.bounds) - minX(line.bounds)) < 6 &&
          Math.abs(midY(other.bounds) - midY(line.bounds)) < line.bounds.height * 0.6,
      );
    const lone = lines.filter(
      (line) =>
        /^(?!0)\d+(?:\.\d+)*\.$/u.test(line.text.trim()) &&
        !endsAWord(line) &&
        midY(line.bounds) > bottom &&
        maxY(line.bounds) < own - 1 &&
        minX(line.bounds) >= left - 2 &&
        minX(line.bounds) < right,
    );
    if (lone.length === 0) return bottom;
    return Math.max(bottom, Math.max(...lone.map((line) => maxY(line.bounds))) + 2);
  },

  /**
   * `bottom` lowered to the end of options that are drawings, set in rows: the last row is as tall as the one above it
   * (FQ 715 2026, item 7.3: the field lines of (C) and (D) were cut at their ions' names). Never into the footer.
   */
  belowDrawnOptions(page: PageText, question: ExamQuestion, bottom: number): number {
    const lines = linesOf(page, 0, page.text.length).filter((line) => line.text.trim() !== "");
    const rows = lines
      .filter((line) => /^\([A-H]\)$/u.test(line.text.trim()) && maxY(line.bounds) < minY(question.labelBounds))
      .map((line) => maxY(line.bounds))
      .sort((a, b) => b - a)
      .filter((top, index, all) => index === 0 || all[index - 1]! - top > 6);
    if (rows.length < 2) return bottom;
    const height = rows[rows.length - 2]! - rows[rows.length - 1]!;
    if (height < 60) return bottom;
    const end = rows[rows.length - 1]! - height + 4;
    const under = lines.filter((line) => maxY(line.bounds) <= bottom + 1).map((line) => maxY(line.bounds) + 4);
    return Math.min(bottom, Math.max(end, page.mediaBox.y + 40, ...under));
  },

  /**
   * `bottom` lowered through the lines that go on right under it, in the question's columns: each less than two lines'
   * leading from the one above, none a label, a part's heading or the page's footer.
   */
  continuedDown(page: PageText, question: ExamQuestion, bottom: number, typical: number): number {
    const left = minX(question.bounds) - 6;
    const right = maxX(question.bounds) + 6;
    const below = linesOf(page, 0, page.text.length)
      .filter(
        (line) =>
          line.text.trim() !== "" &&
          maxY(line.bounds) <= bottom + typical &&
          minX(line.bounds) >= left &&
          maxX(line.bounds) <= right,
      )
      .sort((a, b) => maxY(b.bounds) - maxY(a.bounds));
    let edge = bottom;
    for (const line of below) {
      if (midY(line.bounds) >= edge) continue;
      if (edge - maxY(line.bounds) > typical * 1.8) break;
      const text = line.text.trim();
      if (
        isPageFooter(text) ||
        /^(?:\d+(?:\.\d+)*\.|[A-D]\.\d+\.?)\s/u.test(text) ||
        /^(?:Part|Parte|Partie|Grupo|Group)\b/iu.test(text)
      )
        break;
      edge = minY(line.bounds) - 2;
    }
    return edge;
  },

  /**
   * The top of a question's area raised over the maths of its first line that rises above it: a matrix's first row
   * («0 0 −1» over «A = (…)»), a fraction's numerator, a vector's arrow. Cut at the label's line, the matrix read as
   * 2×3 and «dx\u20D7/dt» lost its arrow (review of 2026-11-23, an ODE exercise). Only short lines set to the right of the
   * label, touching the area or a few points over it, count: never the previous question's text, which starts at the
   * margin or the text's indent and sits a line's leading away. `labels`: the column's labels; maths nearer the one
   * above is that question's: the denominator of «(b) y′ = ty/(1 + t²)» was taken for (c)'s, and (b) lost it.
   */
  withTallMathAbove(
    label: Rect,
    typical: number,
    page: PageText,
    left: number,
    right: number,
    top: number,
    labels: readonly Rect[] = [],
  ): number {
    const lines = linesOf(page, 0, page.text.length).filter((line) => line.text.trim() !== "");
    // One pass from the area's own top: what straddles it, never what sits on what straddles it (a vector's arrow on
    // the part's line, then the previous part's matrix over that arrow).
    let raised = top;
    // A line set on the row of text over the area, beside words that start at the label's column, is that row's: the
    // «x→0 sin(3x)/x» of «2. Calcula lim» (tall with its index) is question 2's, and taking it for 3's maths made 3's
    // area cover 2's line, so a click on 2 opened 3 (overnight test of 2026-12-12, case 02b).
    const onRowAbove = (line: { bounds: Rect }) =>
      lines.some(
        (other) =>
          other !== line &&
          minX(other.bounds) <= maxX(label) + 24 &&
          maxX(other.bounds) <= minX(line.bounds) + 4 &&
          midY(other.bounds) > top + 1 &&
          midY(other.bounds) >= minY(line.bounds) &&
          midY(other.bounds) <= maxY(line.bounds),
      );
    // A tall bracket's box hangs far from where it is drawn: it says nothing of whose it is.
    const isOfAnother = (line: { text: string; bounds: Rect }) =>
      /[\p{L}\p{N}]/u.test(line.text) &&
      labels.some(
        (other) =>
          midY(other) > midY(label) + 2 &&
          Math.abs(midY(other) - midY(line.bounds)) < Math.abs(midY(label) - midY(line.bounds)),
      );
    for (let round = 0; round < 1; round += 1) {
      let over = lines.filter(
        (line) =>
          !onRowAbove(line) &&
          !isOfAnother(line) &&
          maxY(line.bounds) > top &&
          minY(line.bounds) <= top + typical * 0.35 &&
          minX(line.bounds) > maxX(label) + 24 &&
          maxX(line.bounds) <= right + 4 &&
          minX(line.bounds) >= left &&
          line.bounds.width < (right - left) * 0.4 &&
          !/^(?:\(?[A-Za-z0-9]{1,4}\)|\d+(?:\.\d+)*\.)(?:\s|$)/u.test(line.text.trim()),
      );
      // Maths of the label's line runs on from it. Past a wide blank it is a figure's label («IS», «a» of the circuit
      // beside «b) Determine a resistência…»), which cut the last line of a) off.
      const row = [
        ...over,
        ...lines.filter(
          (line) =>
            minY(line.bounds) <= midY(label) && maxY(line.bounds) >= midY(label) && maxX(line.bounds) > maxX(label),
        ),
      ].sort((a, b) => minX(a.bounds) - minX(b.bounds));
      let reach = maxX(label);
      for (const line of row) if (minX(line.bounds) <= reach + 40) reach = Math.max(reach, maxX(line.bounds));
      over = over.filter((line) => minX(line.bounds) <= reach);
      if (over.length === 0) break;
      raised = Math.max(...over.map((line) => maxY(line.bounds))) + 1;
      // The pieces of the same formula that touch what was taken and stand right beside it: a matrix's tall
      // bracket, drawn in two pieces, whose top piece rose past its first row (CDI3 2025/26, 1(a)).
      const near = (line: { bounds: Rect }) =>
        over.some(
          (taken) =>
            minX(line.bounds) < maxX(taken.bounds) + 30 &&
            maxX(line.bounds) > minX(taken.bounds) - 30 &&
            minY(line.bounds) <= maxY(taken.bounds) &&
            maxY(line.bounds) > maxY(taken.bounds),
        );
      const touching = lines.filter(
        (line) => !over.includes(line) && minX(line.bounds) > maxX(label) + 24 && line.bounds.width < 40 && near(line),
      );
      if (touching.length > 0) raised = Math.max(raised, ...touching.map((line) => maxY(line.bounds) + 1));
    }
    return raised;
  },

  /**
   * The bottom of a question's area above a stray fragment far under its text («−8π» alone at the right, half a page
   * down): with no figure named, a few characters past a wide blank are not the question's, and showed on the stage
   * as if they were (review of 2026-11-23, the ODE exercise). The area then ends a little under its last line.
   */
  withoutStrayBelow(
    question: ExamQuestion,
    page: PageText,
    left: number,
    right: number,
    top: number,
    bottom: number,
    typical: number,
  ): number {
    if (PDFQuestionReading.namesFigure(question.text)) return bottom;
    const inside = linesOf(page, 0, page.text.length)
      .filter(
        (line) =>
          line.text.trim() !== "" &&
          midY(line.bounds) > bottom &&
          midY(line.bounds) < top &&
          maxX(line.bounds) > left &&
          minX(line.bounds) < right,
      )
      .sort((a, b) => maxY(b.bounds) - maxY(a.bounds));
    if (inside.length < 2) return bottom;
    for (let index = 1; index < inside.length; index += 1) {
      const gap = minY(inside[index - 1]!.bounds) - maxY(inside[index]!.bounds);
      if (gap <= typical * 2.5) continue;
      const below = inside.slice(index);
      const characters = below.reduce((sum, line) => sum + line.text.replace(/\s+/gu, "").length, 0);
      if (below.length <= 2 && characters <= 8)
        return Math.max(bottom, Math.min(...inside.slice(0, index).map((line) => minY(line.bounds))) - typical * 0.5);
      return bottom;
    }
    return bottom;
  },

  /**
   * The bottom of a question's area without the page's footer («4», «Página 4/12») and the blank paper above it
   * (QuestionRegion: `footerTop`, then «down to its last ink»). The area ends above any footer line in it; with no
   * figure named in the question, just under its last line of text. A question that names a figure keeps the space,
   * where its drawing may be (the text layer does not see drawings).
   */
  withoutFooterBelow(
    question: ExamQuestion,
    page: PageText,
    left: number,
    right: number,
    top: number,
    bottom: number,
  ): number {
    const inside = linesOf(page, 0, page.text.length).filter(
      (line) =>
        line.text.trim() !== "" &&
        midY(line.bounds) > bottom &&
        midY(line.bounds) < top &&
        maxX(line.bounds) > left &&
        minX(line.bounds) < right,
    );
    // A footer is the last thing in the area: a number with text under it is a formula's own («1», «25», the powers of
    // MatA 2026 12's centred formula), and taken for a footer it cut the question off at its formula, so a click on
    // the rest of it found no question (review of 2026-11-23, C3).
    const lastNumbers = inside
      .filter(
        (line) =>
          PDFQuestionReading.isPageFooter(line.text) &&
          !inside.some(
            (other) => !PDFQuestionReading.isPageFooter(other.text) && maxY(other.bounds) < minY(line.bounds) - 1,
          ) &&
          // And it stands alone on its row: a fraction's denominator («2», «4» of «Σ (k/2) = n(n+1)/4, n ∈ N») has
          // the sum's «k=1» and the «, n ∈ N.» beside it, and taken for the footer it cut the formula in half on the
          // stage (Dinis, 2026-12-19, CDI I 1.º teste, question 2).
          !inside.some(
            (other) =>
              !PDFQuestionReading.isPageFooter(other.text) &&
              minY(other.bounds) < maxY(line.bounds) - 1 &&
              maxY(other.bounds) > minY(line.bounds) + 1,
          ),
      )
      .sort((a, b) => minY(a.bounds) - minY(b.bounds));
    // And it is the run of lines at the bottom of the page, one under the other: the numbers of a graph's axis drawn
    // over it («0», «−2» under a velocity graph's time axis) are not, though no text is under them, and taken for the
    // footer they cut the graph off at its axis (Dinis, 2026-12-08, «Reading a Velocity Graph»).
    const footers: typeof lastNumbers = [];
    for (const line of lastNumbers) {
      const previous = footers[footers.length - 1];
      if (previous && minY(line.bounds) - maxY(previous.bounds) > Math.max(previous.bounds.height, 8) * 1.5) break;
      footers.push(line);
    }
    if (footers.length === 0) return bottom;
    const footerTop = Math.max(...footers.map((line) => maxY(line.bounds)));
    const text = inside.filter((line) => !footers.includes(line) && minY(line.bounds) > footerTop);
    let edge = Math.max(bottom, footerTop + 2);
    if (text.length > 0 && !PDFQuestionReading.namesFigure(question.text)) {
      edge = Math.max(edge, Math.min(...text.map((line) => minY(line.bounds))) - 4);
    }
    return edge;
  },

  /** The question's words name something drawn: a figure, graph, table, diagram or circuit. */
  namesFigure(text: string): boolean {
    return /\b(?:fig(?:ura|ure)?s?\.?|gr[aá]fic[oa]s?|graphs?|tabelas?|tables?|esquemas?|diagram(?:a|as)?s?|circuit(?:o|os)?s?|representad[oa]s?|referencial)\b/iu.test(
      text,
    );
  },

  /** A group's statement ("5.") whose parts ("5.1.", "5.2.") are printed under it on this page. */
  isGroupStem(question: ExamQuestion, all: readonly ExamQuestion[]): boolean {
    return (
      question.label === question.group &&
      all.some((other) => other.group === question.group && other.label !== question.label)
    );
  },

  /**
   * The usual height of a label on the page: a label stretched by a tall bracket next to it ("(f)  (e^{2x} …)^8") is
   * brought back to it.
   */
  typicalLabelHeight(all: readonly ExamQuestion[]): number {
    const heights = all
      .map((question) => question.labelBounds.height)
      .filter((height) => height > 1)
      .sort((a, b) => a - b);
    return heights.length === 0 ? 12 : heights[Math.floor(heights.length / 2)]!;
  },

  /** `box` as tall as one line of text, around its middle, when a tall glyph stretched it. */
  lineBox(box: Rect, typical: number): Rect {
    if (box.height <= typical * 1.6) return box;
    return { x: box.x, y: midY(box) - typical / 2, width: box.width, height: typical };
  },

  /** The top of the line that ends the paper ("FIM", "COTAÇÕES", "END OF TEST") under `top` on `page`. */
  endMarkTop(page: PageText, top: number): number | null {
    let found: number | null = null;
    for (const match of page.text.matchAll(
      /^[ \t]*(FIM|Fim|FIM DA PROVA|COTAÇÕES|Cotações|END OF TEST|END OF EXAM|THE END)[ \t]*$/gmu,
    )) {
      const start = match.index + match[0].indexOf(match[1]!);
      const box = selectionBounds(page, start, match[1]!.length);
      if (box && maxY(box) < top) found = Math.max(found ?? -Infinity, maxY(box));
    }
    return found;
  },

  /** The top of the first printed solution heading under `top` on `page` («Solução do problema 3.2.9», «Resolução»). */
  solutionMarkTop(page: PageText, top: number): number | null {
    let found: number | null = null;
    for (const match of page.text.matchAll(
      /^[ \t]*(Soluç(?:ão|ões)|Resoluç(?:ão|ões)|Solutions?)(?=[ \t:.]|$)[^\n]{0,40}$/gmu,
    )) {
      const start = match.index + match[0].indexOf(match[1]!);
      const box = selectionBounds(page, start, match[1]!.length);
      if (box && maxY(box) < top) found = Math.max(found ?? -Infinity, maxY(box));
    }
    return found;
  },

  /**
   * Every part label of the page's text («f)», «(b)», «iv)») that starts something: blank page before it on its
   * line, so not a bracket closing a formula («(1 + x)»). Page points.
   */
  partLabelBoxes(page: PageText): Rect[] {
    const cached = partLabelCache.get(page);
    if (cached) return cached;
    const boxes: Rect[] = [];
    for (const match of page.text.matchAll(/(?<![^\s])(?:\([a-z] \)|\(?(?:[a-z]|[ivx]{2,4})\))/gu)) {
      const box = selectionBounds(page, match.index, match[0].length);
      if (!box || box.width <= 0 || box.height <= 0) continue;
      const before = { x: minX(box) - 14, y: midY(box) - 1, width: 13, height: 2 };
      if (charactersTouching(page, before).trim() === "") boxes.push(box);
    }
    partLabelCache.set(page, boxes);
    return boxes;
  },

  /** A part of a grid has another part label beside it, on its row, in another column. */
  isInGrid(label: Rect, typical: number, labels: readonly Rect[]): boolean {
    return labels.some(
      (other) => Math.abs(midY(other) - midY(label)) < typical * 2.5 && Math.abs(minX(other) - minX(label)) > 60,
    );
  },

  /**
   * The top and bottom of a grid part's row (page points): the column's lines (between `left` and `right`) that are
   * nearer this label than the labels above and under it in its column, a fraction's lines included. Where those
   * lines' boxes and the next row's overlap, the Mac cuts at the line of pixels with the least ink between them; the
   * core has no picture of the page, so the cut is halfway, the Mac's own fallback. Null when not in a grid.
   */
  gridRowBand(
    label: Rect,
    typical: number,
    left: number,
    right: number,
    all: readonly ExamQuestion[],
    page: PageText,
  ): { top: number; bottom: number } | null {
    const lineBox = (box: Rect) => PDFQuestionReading.lineBox(box, typical);
    const parts = PDFQuestionReading.partLabelBoxes(page).map(lineBox);
    if (!PDFQuestionReading.isInGrid(label, typical, parts)) return null;
    // The labels of its column: parts under one another, and the question's number set out to their left.
    const column = [...parts, ...all.map((question) => lineBox(question.labelBounds))].filter(
      (box) => minX(box) > minX(label) - 40 && minX(box) < minX(label) + 15 && Math.abs(midY(box) - midY(label)) > 2,
    );
    const aboveMids = column.filter((box) => midY(box) > midY(label)).map(midY);
    const belowMids = column.filter((box) => midY(box) < midY(label)).map(midY);
    const above = aboveMids.length > 0 ? Math.min(...aboveMids) : null;
    const below = belowMids.length > 0 ? Math.max(...belowMids) : null;
    const upper = above !== null ? (midY(label) + above) / 2 : midY(label) + typical * 2.5;
    const lower = below !== null ? (midY(label) + below) / 2 : midY(label) - typical * 2.5;
    const lines = PDFQuestionReading.pageLines(page).filter(
      (line) => Rects.midX(line) > left && Rects.midX(line) < right,
    );
    const own = lines
      .filter((line) => midY(line) <= upper && midY(line) >= lower)
      .reduce<Rect>((all, line) => Rects.union(all, line)!, label);
    // The lines of the rows above and under, down to (up to) their labels' middle.
    const upperRow = above !== null ? lines.filter((line) => midY(line) > upper && midY(line) <= above + typical) : [];
    const lowerRow = below !== null ? lines.filter((line) => midY(line) < lower && midY(line) >= below - typical) : [];
    let top = maxY(own) + 3;
    let bottom = minY(own) - 3;
    if (upperRow.length > 0) {
      const next = Math.min(...upperRow.map(minY));
      top = next >= maxY(own) ? maxY(own) + Math.min(3, (next - maxY(own)) / 2) : (next + maxY(own)) / 2;
    }
    if (lowerRow.length > 0) {
      const next = Math.max(...lowerRow.map(maxY));
      bottom = next <= minY(own) ? minY(own) - Math.min(3, (minY(own) - next) / 2) : (next + minY(own)) / 2;
    }
    // A label's box stretched by a tall sign on its line («f) √(1−x)») is taller than its row: one line will do.
    if (top - bottom < Math.min(label.height, typical)) return null;
    return { top, bottom };
  },

  /** The page's lines of text (their boxes). */
  pageLines(page: PageText): Rect[] {
    const cached = lineCache.get(page);
    if (cached) return cached;
    const lines = linesOf(page, 0, page.text.length)
      .map((line) => line.bounds)
      .filter((box) => box.width > 0 && box.height > 0);
    lineCache.set(page, lines);
    return lines;
  },

  make(question: ExamQuestion, page: PageText, placement: Placement): PDFQuestionRead | null {
    const all = questionsOn(page);
    const area = PDFQuestionReading.questionArea(question, all, headingBounds(page), page);
    if (area.width <= 20 || area.height <= 8) return null;
    const stem = PDFQuestionReading.stemArea(question, area, all);
    const own = PDFQuestionReading.isGroupStem(question, all)
      ? PDFQuestionReading.groupStatement(question, area, page)
      : PDFQuestionReading.statement(area, question.text, page, []);
    const stemText = stem
      ? PDFQuestionReading.statement(stem, "", page, [])
      : (PDFQuestionReading.carriedStem(question, page) ?? "");
    const text = stemText === "" ? own : stemText + "\n" + own;
    // A group with no statement of its own («(1) (a) Determine …», «(b) …»): what is over the clicked part is only the
    // first part. It still goes to the model (the (b) uses the matrix A of (a)), but it is not shown over the part
    // (prompt of 2026-11-24, point 1).
    const shownStem = stem && stemText !== "" && !PDFQuestionReading.groupHasNoStatement(question, all) ? stem : null;
    const exam: ExamQuestion = {
      ...question,
      bounds: area,
      text,
      groupText: question.groupLabels.length > 1 ? question.groupText : text,
      ...(shownStem === null && stem ? { statementBounds: null, statementPageIndex: null } : {}),
    };
    const regions = PDFQuestionReading.modelRegions(shownStem, area, []);
    return {
      exam,
      page,
      placement,
      area,
      regions,
      screenFrame: Placements.toScreen(placement, PDFQuestionReading.stackedArea(regions)!),
      supportText: PDFQuestionReading.supportText(question, page),
    };
  },

  /**
   * The page regions the question is read from: the statement above the part (when it has one), then the part with its
   * figures. Less than a line between them (the first part, right under it): the part starts where the statement ends,
   * so a label whose box is short (bold "a)" of a Type 1 font) doesn't have the top of its line cut off under
   * "Considere o circuito da figura." (Eletrotecnia, problem 5).
   */
  modelRegions(stem: Rect | null, area: Rect, figures: readonly Rect[]): Rect[] {
    let own = figures.reduce((all, figure) => Rects.union(all, figure)!, area);
    if (stem && minY(stem) > maxY(own) && minY(stem) - maxY(own) <= 14) {
      own = { x: own.x, y: own.y, width: own.width, height: minY(stem) - minY(own) };
    }
    return stem ? [stem, own] : [own];
  },

  /** Where a part's shared statement is printed above it on the same page, across the part's width, or a worksheet's
   * data before its first question (`withPagePreamble`, the only statement a question that is not a part has); null
   * for any other question. */
  stemArea(question: ExamQuestion, area: Rect, all: readonly ExamQuestion[] = []): Rect | null {
    const bounds = question.statementBounds;
    if (question.statementPageIndex !== null || !bounds) return null;
    if (minY(bounds) <= minY(area)) return null;
    const left = Math.min(minX(bounds), minX(area));
    const right = Math.max(maxX(bounds), maxX(area));
    // The statement ends above the group's first part, even when the text layer stores the parts' labels inside it
    // ("5.1. 5.2. Mostre …").
    const typical = PDFQuestionReading.typicalLabelHeight(all);
    const firstParts = all
      .filter(
        (other) =>
          other.group === question.group && other.label !== question.group && other.pageIndex === question.pageIndex,
      )
      .map((other) => maxY(PDFQuestionReading.lineBox(other.labelBounds, typical)) + 2);
    const bottom = Math.max(minY(bounds), maxY(area), ...firstParts);
    if (maxY(bounds) - bottom <= 4) return null;
    return { x: left, y: bottom, width: right - left, height: maxY(bounds) - bottom };
  },

  /** The words of a part's shared statement when it is printed on the page before. */
  carriedStem(question: ExamQuestion, page: PageText): string | null {
    if (question.label === question.group || question.statementPageIndex === null || !question.statementBounds)
      return null;
    const previous = page.page(question.statementPageIndex);
    if (!previous) return null;
    const text = PDFQuestionReading.statement(question.statementBounds, "", previous, []);
    return text === "" ? null : text;
  },

  /**
   * The source text a reading question is about (a poem, an excerpt, «Texto A»): what the page prints before the
   * question, with the page before in front when this page introduces no text before it (the passage on the left
   * page of a spread), from the last «Leia…»/«Texto B»/«Read…» line on (the first one for a question about both
   * texts), with the exam's line numbers («5\tNum trem de praça…») and without page footers. At most `supportLimit`
   * characters (`PDFQuestionRead.supportText(before:on:)` @ 5701363).
   */
  supportText(question: ExamQuestion, page: PageText): string | null {
    // «5. Considere o texto seguinte.», «1. Read the text below and decide…»: the question prints its own text, and
    // what comes before it is another question's.
    if (PDFQuestionReading.printsItsText(question) && !PDFQuestionReading.refersToSeveralTexts(question.groupText))
      return null;
    const several = PDFQuestionReading.refersToSeveralTexts(question.groupText);
    const own = PDFQuestionReading.linesBefore(question, passageLinesOf(page));
    // «Considere o espectro do carbono», inside the question before: its data, not a text.
    const unasked = new Set(PDFQuestionReading.beforeQuestions(own, page));
    const isStart = (line: PassageLine) =>
      PDFQuestionReading.isSourceStart(line.text) &&
      (unasked.has(line) || !/^(considere|observe|atente)\b/.test(folded(line.text.trim())));
    let lines = own;
    // The passage is on a page before (the left page of a spread, or two pages back with other questions between)
    // when this page introduces none before the question.
    for (let back = 1; back <= PDFQuestionReading.supportPagesBack && !lines.some(isStart); back += 1) {
      const previous = page.page(page.index - back);
      if (!previous) break;
      lines = [...passageLinesOf(previous), ...lines];
      // The question's group starts here with no text: the ones further back are another group's.
      if (lines.some((line) => PDFQuestionReading.isGroupHeading(line.text))) break;
    }
    const start = lines.findLastIndex(isStart);
    if (start < 0) {
      // No text is introduced: what the page prints before its first question, never the questions before this one.
      const preamble = PDFQuestionReading.beforeQuestions(own, page);
      return preamble.length > 0 ? PDFQuestionReading.supportTextFrom(preamble, question.groupText) : null;
    }
    if (several) return PDFQuestionReading.supportTextFrom(lines, question.groupText);
    // A group that starts after the text («GRUPO III», «Parte C») is not about it.
    const after = lines.slice(start + 1);
    if (after.some((line) => PDFQuestionReading.isGroupHeading(line.text))) return null;
    return PDFQuestionReading.supportTextFrom(
      [lines[start]!, ...PDFQuestionReading.beforeQuestions(after, page)],
      question.groupText,
    );
  },

  /** How many pages back the text a question reads may be: a long text, then a page of questions on it, then another. */
  supportPagesBack: 3,

  /** «GRUPO II», «Parte B», «PART C – Writing»: a new group, whose questions are not about the text before it. */
  isGroupHeading(line: string): boolean {
    return /^(grupo|parte|part|partie|section|seccao|secao) ([ivx]+|[a-h]|\d)\b(?![.)]?\d)/.test(folded(line.trim()));
  },

  /** The question's own first lines introduce a text it prints itself. */
  printsItsText(question: ExamQuestion): boolean {
    const label = question.label.split(".").pop() ?? question.label;
    const lines = question.text.split(/\r\n|\n|\r/u).map((line) => folded(line.trim()));
    const at = Math.max(
      0,
      lines.findIndex((line) => line.startsWith(label + ".") || line.startsWith(label + ")")),
    );
    const intro = lines.slice(at, at + 2).join(" ");
    // A question that only names the text («Leia o texto seguinte e responda») prints more than those lines.
    if (characterCount(question.text) < 250) return false;
    return /\b(considere|leia|le|atente|observe|read|lisez|consider)\b.{0,60}\b(seguintes?|below|following|suivante?s?|que se segue|ci-dessous)\b/.test(
      intro,
    );
  },

  /** `lines` up to the first question printed in them (the labels of `page` and of the pages before it). */
  beforeQuestions(lines: readonly PassageLine[], page: PageText): PassageLine[] {
    const labels = new Set<string>();
    for (let back = 0; back <= PDFQuestionReading.supportPagesBack; back += 1) {
      const other = back === 0 ? page : page.page(page.index - back);
      if (other) for (const found of questionsOn(other)) labels.add(found.label.replace(/^[IVX]+\.|^[A-Z]\./u, ""));
    }
    const first = lines.findIndex((line) => {
      const label = /^(\d{1,2}(?:\.\d{1,2})*)[.)]\s+\S/u.exec(line.text.trim())?.[1];
      return label !== undefined && labels.has(label);
    });
    return first < 0 ? [...lines] : lines.slice(0, first);
  },

  /**
   * The most a support text holds: the Cesário Verde stanzas with their notes are ~1 500 characters, a long prose
   * excerpt ~4 000. About 1 500 input tokens at most.
   */
  supportLimit: 6_000,

  /** `lines` (what the page prints before a question) as the support text sent with `question`. */
  supportTextFrom(lines: readonly PassageLine[], question: string): string | null {
    const kept = lines.filter((line) => !PDFQuestionReading.isPageFooter(line.text) && line.text.trim() !== "");
    const starts = kept.flatMap((line, index) => (PDFQuestionReading.isSourceStart(line.text) ? [index] : []));
    const first = (PDFQuestionReading.refersToSeveralTexts(question) ? starts[0] : starts[starts.length - 1]) ?? 0;
    let numbering = true;
    let text = "";
    for (const line of kept.slice(first)) {
      const trimmed = line.text.trim();
      // The exam numbers the passage's lines; its source and notes after it are not lines of it.
      if (PDFQuestionReading.isSourceEnd(trimmed)) numbering = false;
      const row = numbering && line.number !== null ? `${line.number}\t${trimmed}` : trimmed;
      text += (text === "" ? "" : "\n") + row;
    }
    const normalized = normalizeText(text).trim();
    if (normalized === "") return null;
    // No «Leia…» line: the nearest text to the question. With one: the passage from its start.
    const characters = Array.from(normalized);
    if (characters.length <= PDFQuestionReading.supportLimit) return normalized;
    return starts.length === 0
      ? characters.slice(-PDFQuestionReading.supportLimit).join("")
      : characters.slice(0, PDFQuestionReading.supportLimit).join("");
  },

  /** The page's lines before `question`: up to its first line (or its label at the start of a line). */
  linesBefore(question: ExamQuestion, lines: readonly PassageLine[]): PassageLine[] {
    const firstLine = (question.text.split(/\r\n|\n|\r/u)[0] ?? "").trim();
    const escaped = question.label.replace(/[.*+?^${}()|[\]\\]/gu, "\\$&");
    const label = new RegExp("^" + escaped + "[.)]\\s", "u");
    const head = Array.from(firstLine).slice(0, 20).join("");
    const starts = lines.findIndex((line) => {
      const text = line.text.trim();
      if (characterCount(firstLine) >= 20 && text.startsWith(head)) return true;
      return label.test(text);
    });
    return lines.slice(0, starts < 0 ? lines.length : starts);
  },

  /**
   * «Leia o texto…», «Leia as cinco estrofes seguintes», «Texto B», «Read the text below», «Lê o excerto»: where a
   * source text is introduced.
   */
  isSourceStart(line: string): boolean {
    const lowered = folded(line.trim());
    return (
      /^(leia|le|leiam|read|lisez|lee|atente|observe|considere) (o|a|os|as|com|atentamente|the|this|these|carefully|le|la|les|el)\b/.test(
        lowered,
      ) ||
      // «You are going to read a text about social media.», «Vai ler um texto…»
      /^(you (are going to|will) read|vai ler|vous allez lire)\b/.test(lowered) ||
      /^(texto|text|documento|document|excerto|extract|passage|poema|poem) ?([a-d1-4]|i{1,3}|iv)?\.?$/.test(lowered)
    );
  },

  /** The source under a passage («Cesário Verde, Cânticos do Realismo, …, p. 123.») or its notes: no line numbers. */
  isSourceEnd(line: string): boolean {
    return (
      /^(NOTAS?|Notas?|Notes?|Vocabul[aá]rio|Glossary)(?![\p{L}\p{N}_])/u.test(line) || /,\s*(p|pp)\.\s*\d/.test(line)
    );
  },

  /** «Prova 639.V1/1.ª F. • Página 6/ 14», «Page 3 of 12», «– 4 –»: not part of the text. */
  isPageFooter(line: string): boolean {
    return isPageFooter(line);
  },

  /**
   * The first relation sign `text` (the text layer) has more of than `reading` (LaTeX or Unicode), or null. The text
   * layer keeps relation signs on the line even where it flattens the rest: a reading with fewer lost a side of the
   * formula (CDI 1(e) read as «\frac{1}{x},» for «x < 1/x,») (`PDFQuestionRead.lostRelation` @ 5701363).
   */
  lostRelation(text: string, reading: string): string | null {
    return PDFQuestionReading.relationCounts(text, reading).find((count) => count.reading < count.text)?.sign ?? null;
  },

  /** Each relation sign, as often as `text` (the text layer, its negated signs composed) and `reading` have it. */
  relationCounts(text: string, reading: string): { sign: string; text: number; reading: number }[] {
    const count = (pattern: RegExp, string: string) => Array.from(string.matchAll(pattern)).length;
    const signs: [string, RegExp, RegExp][] = [
      ["≤", /≤|⩽/g, /≤|⩽|\\leq?(?![A-Za-z])|\\leqslant/g],
      ["≥", /≥|⩾/g, /≥|⩾|\\geq?(?![A-Za-z])|\\geqslant/g],
      ["<", /</g, /<|\\lt(?![A-Za-z])/g],
      [">", />/g, />|\\gt(?![A-Za-z])/g],
      ["≠", /≠/g, /≠|\\neq?(?![A-Za-z])/g],
      ["=", /=/g, /(?<![<>!\\])=|\\eq(?![A-Za-z])/g],
    ];
    const composed = negatedRelations(text);
    return signs.map(([sign, onPage, inReading]) => ({
      sign,
      text: count(onPage, composed),
      reading: count(inReading, reading),
    }));
  },

  /**
   * The reading is one relation sign short of the text layer, and no more: the page has two or more and the reading
   * kept all the others, none swapped for another. A layer that stores a sign twice or splits one is the likelier
   * cause, so the reading may still be shown rather than the crop. Not when the only relation is lost (a side of it
   * gone), nor a sign read as another («=» for «≠»: wrong maths) (`isMinorRelationShortfall` @ 5701363).
   */
  isMinorRelationShortfall(text: string, reading: string): boolean {
    const counts = PDFQuestionReading.relationCounts(text, reading);
    const shortfall = counts.reduce((sum, count) => sum + Math.max(0, count.text - count.reading), 0);
    const swapped = counts.some((count) => count.reading > count.text);
    const onPage = counts.reduce((sum, count) => sum + count.text, 0);
    return shortfall === 1 && !swapped && onPage >= 2;
  },

  /** The reading writes a root with an index: «\sqrt[3]{…}», «\root 3 \of», «∛». */
  readsRootIndex(text: string): boolean {
    return text.includes("\\sqrt[") || text.includes("\\root") || text.includes("∛") || text.includes("∜");
  },

  /** «os textos A e B», «Texto A», «both texts»: the question is about more than the last passage. */
  refersToSeveralTexts(question: string): boolean {
    return /\btextos\b|\btexto a\b|\btext a\b|\bboth (texts|passages|poems)\b|\btwo (texts|passages|poems)\b|\bdois (textos|poemas)\b/.test(
      folded(question),
    );
  },

  /** What the page prints before the question: up to its first line, or else up to its label. */
  textBefore(label: string, text: string, page: string): string | null {
    const first = (text.split(/\r\n|\n|\r/u).find((line) => line !== "") ?? "").trim();
    for (const length of [40, 20]) {
      if (characterCount(first) < length) continue;
      const at = page.indexOf(Array.from(first).slice(0, length).join(""));
      if (at >= 0) return page.slice(0, at);
    }
    const escaped = label.replace(/[.*+?^${}()|[\]\\]/gu, "\\$&");
    const match = new RegExp("^\\s*" + escaped + "[.)]\\s", "mu").exec(page);
    return match ? page.slice(0, match.index) : null;
  },

  /** The words of the question without those inside its figures: the area minus each figure's box. */
  statement(region: Rect, fallback: string, page: PageText, figures: readonly Rect[]): string {
    let pieces = [Rects.inset(region, 2, 1)];
    for (const figure of figures) {
      pieces = pieces.flatMap((piece) => PDFQuestionReading.subtract(Rects.inset(figure, -1, -1), piece));
    }
    // Reading order: top to bottom, and left to right on one level.
    pieces.sort((a, b) => (Math.abs(maxY(a) - maxY(b)) > 2 ? maxY(b) - maxY(a) : minX(a) - minX(b)));
    const out: string[] = [];
    for (const piece of pieces) {
      if (piece.width <= 3 || piece.height <= 3) continue;
      const selection = selectionIn(page, piece);
      if (!selection) continue;
      for (const line of selection.text.split(/\r\n|\n|\r/u)) {
        const trimmed = line.trim();
        if (trimmed !== "" && out[out.length - 1] !== trimmed) out.push(trimmed);
      }
    }
    // A page number at the foot of the page is not the question's ("4", "Página 1", "Page 2 of 3").
    const last = out[out.length - 1];
    if (last !== undefined && characterCount(last) <= 3 && /^\d+$/u.test(last)) out.pop();
    const footer = out[out.length - 1];
    if (footer !== undefined && /^(?:Página|Pagina|Page|Pág\.)\s*\d+(?:\s*(?:\/|de|of)\s*\d+)?$/iu.test(footer))
      out.pop();
    const text = normalizeText(out.join("\n").replaceAll("ℎ", "h"))
      // A subscript the page sets apart ("V 5") is the symbol's own ("V5").
      .replace(/\b([VIRCLPQU]) (\d)\b/gu, "$1$2")
      .trim();
    // A page whose text can't be read by area: the question's own text, labels and all, is better than none. The
    // detector's own text can run long over a grid's other column (CDI 1(h): 200 characters of i)–q)), so a short
    // part read by area whole is never measured against all of it.
    return characterCount(text) >= Math.max(8, Math.min(characterCount(fallback) / 4, 24)) ? text : fallback;
  },

  /**
   * A group's statement and each of its parts, read one area at a time and in the order they are printed: the text
   * layer may store the parts' labels before their words ("1.1. 1.2. Determine … Indique …")
   * (`PDFQuestionRead.groupStatement` @ 5701363).
   */
  groupStatement(question: ExamQuestion, area: Rect, page: PageText): string {
    const all = questionsOn(page);
    const parts = all.filter((other) => other.group === question.group && other.label !== question.label);
    const typical = PDFQuestionReading.typicalLabelHeight(all);
    const tops = parts.map((part) => maxY(PDFQuestionReading.lineBox(part.labelBounds, typical)) + 2);
    const firstPartTop = tops.length > 0 ? Math.max(...tops) : minY(area);
    const stem = { x: area.x, y: firstPartTop, width: area.width, height: Math.max(maxY(area) - firstPartTop, 1) };
    const pieces = [PDFQuestionReading.statement(stem, question.text, page, [])];
    // Top to bottom, left to right on one row (a grid of parts).
    const ordered = [...parts].sort((a, b) =>
      Math.abs(midY(a.labelBounds) - midY(b.labelBounds)) > typical / 2
        ? midY(b.labelBounds) - midY(a.labelBounds)
        : minX(a.labelBounds) - minX(b.labelBounds),
    );
    for (const part of ordered) {
      const partArea = intersection(PDFQuestionReading.questionArea(part, all, [], page), area);
      if (!partArea) continue;
      const text = PDFQuestionReading.statement(partArea, part.text, page, []);
      if (text !== "") pieces.push(text);
    }
    return pieces.join("\n");
  },

  /** What is left of `rect` when `hole` is taken out: the strips above, below and beside it. */
  subtract(hole: Rect, rect: Rect): Rect[] {
    const overlaps =
      Math.min(maxX(rect), maxX(hole)) > Math.max(minX(rect), minX(hole)) &&
      Math.min(maxY(rect), maxY(hole)) > Math.max(minY(rect), minY(hole));
    if (!overlaps) return [rect];
    const out: Rect[] = [];
    if (maxY(hole) < maxY(rect))
      out.push({ x: rect.x, y: maxY(hole), width: rect.width, height: maxY(rect) - maxY(hole) });
    if (minY(hole) > minY(rect)) out.push({ x: rect.x, y: rect.y, width: rect.width, height: minY(hole) - minY(rect) });
    const bandMinY = Math.max(minY(rect), minY(hole));
    const bandMaxY = Math.min(maxY(rect), maxY(hole));
    if (minX(hole) > minX(rect)) {
      out.push({ x: rect.x, y: bandMinY, width: minX(hole) - minX(rect), height: bandMaxY - bandMinY });
    }
    if (maxX(hole) < maxX(rect)) {
      out.push({ x: maxX(hole), y: bandMinY, width: maxX(rect) - maxX(hole), height: bandMaxY - bandMinY });
    }
    return out;
  },

  /** "A. …", "B) …", "(c) …": a line that starts an option. */
  isOption: (line: string) => /^\s*\(?[A-Ha-h][.)]\s/u.test(line),

  /**
   * Where a click fell, both ways, for the debug file: the point on the page, the page's line there, and the line read
   * on the screen under the click. When those two lines are not the same line, the screen-to-page placement is off
   * (review of 2026-11-23, A1: on a Mac a click read the line 40–60 pt above it).
   */
  clickReport(
    lines: readonly LocatorLine[],
    point: { x: number; y: number },
    placement: Placement,
  ): {
    pagePoint: { x: number; y: number };
    pageLine: string | null;
    screenLine: string | null;
  } {
    const pagePoint = Placements.toPage(placement, point);
    const pageLines = linesOf(placement.page, 0, placement.page.text.length).filter((line) => line.text.trim() !== "");
    const nearest = <T>(items: readonly T[], distance: (item: T) => number) =>
      items.reduce<T | null>((best, item) => (best === null || distance(item) < distance(best) ? item : best), null);
    const pageLine = nearest(pageLines, (line) => Math.abs(midY(line.bounds) - pagePoint.y));
    const screenLine = nearest(lines, (line) => Math.abs(midY(line.rect) - point.y));
    return {
      pagePoint,
      pageLine: pageLine?.text.slice(0, 80) ?? null,
      screenLine: screenLine?.text.slice(0, 80) ?? null,
    };
  },

  /** Where `regions` stacked one under the other stand on the page: from the first one's top, across all their
   * widths, as tall as their heights together. */
  stackedArea(regions: readonly Rect[]): Rect | null {
    const first = regions[0];
    if (!first) return null;
    const left = Math.min(...regions.map(minX));
    const right = Math.max(...regions.map(maxX));
    const height = regions.reduce((sum, region) => sum + region.height, 0);
    return { x: left, y: maxY(first) - height, width: right - left, height };
  },
};

/**
 * The question a click on a label opens in LearnLayer's own reader: a first part printed on its group's line alone
 * (`inlineFirstPart`, the ODE test's «(1) (a)»), and its crop over the maths rising past its first line (a matrix's
 * first row, a vector's arrow; `questionArea`). Any other question keeps its text, so an answer saved for it is still
 * found.
 */
export function readerQuestion(found: ExamQuestion, point: { x: number; y: number }, page: PageText): ExamQuestion {
  const part = PDFQuestionReading.inlineFirstPart(found, point, page);
  const placement: Placement = { page, pageUnitsPerPoint: 1, tx: 0, ty: maxY(page.mediaBox), residual: 0, anchors: 3 };
  const made = PDFQuestionReading.make(part ?? found, page, placement);
  if (!made) return found;
  if (part) return made.exam;
  // A group with no statement of its own: nothing shown over the part (`groupHasNoStatement`).
  const shown = PDFQuestionReading.groupHasNoStatement(found, questionsOn(page))
    ? { ...found, statementBounds: null, statementPageIndex: null }
    : found;
  // Only its top raised, and only by what rises past its first line: the rest of its crop stays the reader's own.
  const top = maxY(made.area);
  const own = maxY(shown.bounds);
  if (top <= own || top - own > 40) return shown;
  return { ...shown, bounds: { ...shown.bounds, height: shown.bounds.height + (top - own) } };
}
