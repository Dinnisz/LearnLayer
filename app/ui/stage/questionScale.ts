// Port of LearnLayer/Problems/QuestionOverlay.swift (Stage.init: the lifted question's scale) @ ref 2026-11-04

/** The stage's margin and the gap from the question to the work (`Stage.edge`, `Stage.gap`), normal and compact. */
export const StageGeometry = {
  edge: (compactWindow: boolean) => (compactWindow ? 12 : 28),
  gap: (compactWindow: boolean) => (compactWindow ? 8 : 16),
};

/** A read line's box over its letters' size: 1.03 to 1.38 on eight papers at two zooms (2026-12-31), 1.17 in the middle. */
const lineOverBody = 1.17;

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
}: {
  body: number;
  compact: boolean;
  fits: number;
  height: number;
  available: number;
  panel?: number;
  compactWindow?: boolean;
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
