// Port of LearnLayer/Problems/QuestionOverlay.swift (Stage.init: the lifted question's scale) @ ref 2026-11-04

/** The stage's margin and the gap from the question to the work (`Stage.edge`, `Stage.gap`), normal and compact. */
export const StageGeometry = {
  edge: (compactWindow: boolean) => (compactWindow ? 12 : 28),
  gap: (compactWindow: boolean) => (compactWindow ? 8 : 16),
};

/** A read line's box over its letters' size: 1.03 to 1.38 on eight papers at two zooms (2026-12-31), 1.17 in the middle. */
const lineOverBody = 1.17;

/** The four choices with their title, and the gap over them. */
const choicesHeight = 160;

/** The body text assumed when no line was read (the Mac's `softened` crop). */
export const assumedBody = 13;

/**
 * The size of a picture's body text on the screen, from the lines read in it (points): the middle height of its lines
 * of prose, or of all its lines when it has none. The page's zoom changes it: taken as 13 pt always, a question on an
 * enlarged page came out at twice the size meant, then shrank when its reading arrived (Dinis, 2026-12-31).
 */
export function bodySize(lines: readonly { text: string; rect: { height: number } }[]): number {
  const prose = lines.filter((line) => line.text.trim().length >= 20);
  const heights = (prose.length > 0 ? prose : lines)
    .map((line) => line.rect.height)
    .filter((height) => height > 0)
    .sort((a, b) => a - b);
  if (heights.length === 0) return assumedBody;
  return Math.min(48, Math.max(8, heights[Math.floor(heights.length / 2)]! / lineOverBody));
}

/**
 * The scale of the lifted question, from the size of its body text on the page (`body`, in points at scale 1):
 * - while it is read (choices, hint, try): body at 17 pt, never wider than the column (`fits`) nor taller than 45 % of
 *   the height;
 * - once the solution is open (`compact`): body at 14 pt, at most 30 % of the height; and when the work has measured
 *   itself (`panel` > 0), the question gives up only the room the work needs, never below 11 pt.
 * `available` is the stage's height and `height` the question's own height at scale 1, in the same points.
 */
export function questionScale({
  body,
  compact,
  fits,
  height,
  available,
  panel = 0,
  compactWindow = false,
  choosing = false,
}: {
  body: number;
  compact: boolean;
  fits: number;
  height: number;
  available: number;
  panel?: number;
  compactWindow?: boolean;
  /** Only the four choices are under the question: it may take the height they leave, to be read. */
  choosing?: boolean;
}): number {
  const perPoint = Math.max(1, body);
  const tall = Math.max(1, height);
  const size = compact ? 14 : 17;
  const share = compact ? 0.3 : 0.45;
  let scale = Math.min(size / perPoint, fits, (available * share) / tall);
  if (compact && panel > 0) {
    const smaller = Math.min(scale, 11 / perPoint);
    const room = available - 2 * StageGeometry.edge(compactWindow) - StageGeometry.gap(compactWindow) - panel;
    scale = Math.max(smaller, Math.min(scale, room / tall));
  }
  // Once the solution is open, a tall question (a statement with its formula, MatA 2026 12) was held to 30 % of the
  // height and read at ~7 pt (reviews of 2026-11-22 and 23, B5; seen on Windows too). It keeps 11 pt while that takes
  // at most 35 % of the height; past that, 35 %. At half the height it left the steps too little room (Dinis,
  // 2026-11-24, MatA 12). The work scrolls under it.
  if (compact) scale = Math.max(scale, Math.min(11 / perPoint, fits, (available * 0.35) / tall));
  // A statement with its map or its table was held to 45 % of the height and read at 7 to 10 pt with the lower half of
  // the window empty (Dinis's exams, 2026-12-31). It keeps 14 pt in the height the choices leave, and less with work
  // under it.
  else {
    scale = Math.max(scale, Math.min(14 / perPoint, fits, questionRoom(available, choosing, compactWindow) / tall));
  }
  return scale;
}

/**
 * The lifted crops laid out as on the page: each one's indent from the leftmost (in page points), and the width they
 * span together. A part indented under its statement stays indented (review of 2026-11-23: «(b)» came out under
 * «(1)», as if the lines had been set again).
 */
export function cropLayout(regions: readonly { x: number; width: number }[]): { indents: number[]; span: number } {
  if (regions.length === 0) return { indents: [], span: 0 };
  const leftmost = Math.min(...regions.map((region) => region.x));
  const rightmost = Math.max(...regions.map((region) => region.x + region.width));
  return { indents: regions.map((region) => region.x - leftmost), span: rightmost - leftmost };
}

/** The height a question being read may take: what the choices leave, or 60 % with a hint or an answer's field under it. */
export function questionRoom(available: number, choosing: boolean, compactWindow: boolean): number {
  return choosing ? available - 2 * StageGeometry.edge(compactWindow) - choicesHeight : available * 0.6;
}

/** What a split question's columns measure: the part's width and scale on the left, the rest's on the right. */
export interface QuestionSplit {
  left: number;
  right: number;
  part: number;
  context: number;
}

export const QuestionSplit = {
  /** Room between the two columns. */
  gap: 32,
  /** The narrowest column of the stage the question is split in. */
  minWidth: 900,
  /** Kept free under the right column: the mascot rests there. */
  foot: 72,

  /**
   * The clicked part on the left, over the choices or the work, and what it is read with (its statement, its figures)
   * on the right, down the whole window. One over the other they shrank to 7 to 10 pt, or pushed the choices off the
   * window (Geografia A 2026 7.1 and 1.3, Dinis, 2026-12-31). Null when the window is too narrow, or when one column
   * already reads well (`stackedBody` its letters' size, `stackedHeight` all it takes). The widths are those that make
   * the smaller of the two letters largest.
   */
  of({
    body,
    width,
    available,
    part,
    context,
    stackedPart,
    stackedBody,
    stackedHeight,
    compactWindow = false,
  }: {
    body: number;
    width: number;
    available: number;
    part: { width: number; height: number };
    context: { width: number; height: number };
    /** The part's own letters in one column: a narrow window doesn't make them small to enlarge a figure's. */
    stackedPart: number;
    stackedBody: number;
    stackedHeight: number;
    compactWindow?: boolean;
  }): QuestionSplit | null {
    if (width < QuestionSplit.minWidth || context.width <= 0 || context.height <= 0) return null;
    if (stackedBody >= 13.5 && stackedHeight <= available * 0.5) return null;
    const perPoint = Math.max(1, body);
    const tall = available - StageGeometry.edge(compactWindow) - QuestionSplit.foot;
    let best: QuestionSplit | null = null;
    for (let share = 0.4; share <= 0.65; share += 0.01) {
      const left = (width - QuestionSplit.gap) * share;
      const right = width - QuestionSplit.gap - left;
      const made = {
        left,
        right,
        part: Math.min(17 / perPoint, left / Math.max(1, part.width), (available * 0.5) / Math.max(1, part.height)),
        context: Math.min(17 / perPoint, right / context.width, tall / context.height),
      };
      const smaller = Math.min(made.part, made.context) - (best ? Math.min(best.part, best.context) : 0);
      if (!best || smaller > 1e-6 || (smaller > -1e-6 && made.part + made.context > best.part + best.context))
        best = made;
    }
    if (!best || best.part * perPoint < Math.min(12, stackedPart)) return null;
    return Math.min(best.part, best.context) * perPoint > stackedBody * 0.95 ? best : null;
  },

  /**
   * The same with the solution open under it: the part at its 14 pt, and its statement and figures small on its right,
   * in the third of the height the question has there. One over the other, the part itself was 3 pt (Geografia A 2026
   * 7.1). Null when one column reads well and is no taller.
   */
  compact({
    body,
    width,
    available,
    part,
    context,
    partScale,
    stackedPart,
    stackedHeight,
  }: {
    body: number;
    width: number;
    available: number;
    part: { width: number; height: number };
    context: { width: number; height: number };
    /** The part's scale were it alone (`questionScale`). */
    partScale: number;
    stackedPart: number;
    stackedHeight: number;
  }): QuestionSplit | null {
    if (width < QuestionSplit.minWidth || context.width <= 0 || context.height <= 0) return null;
    if (stackedPart >= 10.5 && stackedHeight <= available * 0.35) return null;
    const left = part.width * partScale;
    const right = width - QuestionSplit.gap - left;
    if (right < 160) return null;
    const scale = Math.min(14 / Math.max(1, body), right / context.width, (available * 0.32) / context.height);
    return { left, right, part: partScale, context: scale };
  },
};
