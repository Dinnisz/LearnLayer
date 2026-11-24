// Port of LessonEvidence.inPlaceOp, isSingleValue and ringBox (LearnLayer/Lesson/LessonLayer.swift @ ref 2026-11-04):
// how a part of the question is marked where it stands.

import { narrowestWobble, PenRing, type MarkRect } from "../explanation/handDrawn";

export interface InPlaceMark {
  op: string;
  /** The words it marks, when it marks words. */
  quote: string | null;
  note: string | null;
  /** A part of a figure (a label found in it). */
  onFigure: boolean;
  /** On the group's statement, not the question. */
  onStatement?: boolean;
}

export const LessonEvidence = {
  /**
   * How a part is marked where it stands (`zoom`, `underline` and `circle`; any other verb is kept):
   * - a part of a figure with no letters, or a ring with a note: ringed (a label printed in a figure is tinted);
   * - words or a lone value ("5%", "1000 €", "x") on a question that reads clearly: their own letters coloured in the
   *   accent (`tint`). Fewer rings: the student's eye goes to the blue letters (Mac report B; the Mac ringed a value);
   * - on one that does not: a lone value ringed, words underlined (a loop round a run of words runs through the
   *   letters either side of it).
   */
  inPlaceOp(mark: InPlaceMark, legible: boolean): string {
    if (!["zoom", "underline", "circle"].includes(mark.op)) return mark.op;
    // On the group's statement, words or an expression («cos(2π/3)», «y = x²») are coloured where they stand, not
    // boxed (Dinis, Mac report D, point 8: the Swift app keeps the model's ring there); a lone value keeps its verb.
    if (mark.onStatement) {
      const quote = mark.quote?.trim() ?? "";
      // Legible, any quote is coloured where it stands, a lone value too (Dinis, 2026-11-24: colour, not rings).
      return quote !== "" && legible ? "tint" : mark.op;
    }
    // A label printed in a figure («R1», «A», «f») is letters too: coloured where it stands, as the words are (Dinis,
    // 2026-11-22: circle less). Only a part of the drawing with no letters of its own is ringed.
    if (mark.onFigure) return mark.quote !== null && legible ? "tint" : "circle";
    const words = legible ? "tint" : "underline";
    // A box the model drew: a ring stays a ring (it may be on a drawing), anything else is words.
    if (mark.quote === null) return mark.op === "circle" ? "circle" : words;
    // A ring with a note keeps its ring round a value; round a run of words it ran through the lines either side, and
    // in MatA 2026 1 it went round option (A) as if it were a hint at the answer (review of 2026-11-23, B24): words
    // with a note are coloured, the note beside them.
    // Legible, a value with a note is coloured too, its note beside it (Dinis, 2026-11-24: colour, not rings).
    if (mark.op === "circle" && (mark.note ?? "") !== "" && LessonEvidence.isSingleValue(mark.quote))
      return legible ? "tint" : "circle";
    if (LessonEvidence.isSingleValue(mark.quote)) return legible ? "tint" : "circle";
    return words;
  },

  /**
   * One number with at most its unit ("5%", "1000 €", "3 mA", "x³") or one short symbol ("x", "R2", "f(x)"): a value a
   * ring goes round, not a run of words.
   */
  isSingleValue(quote: string): boolean {
    const tokens = quote.split(/\s+/u).filter((token) => token !== "");
    if (tokens.length === 0 || tokens.length > 2) return false;
    if (/\p{N}/u.test(tokens.join(""))) return true;
    if (tokens.length !== 1) return false;
    // No word in it: no run of three letters or more.
    let run = 0;
    let longest = 0;
    for (const ch of Array.from(tokens[0]!)) {
      run = /\p{L}/u.test(ch) ? run + 1 : 0;
      longest = Math.max(longest, run);
    }
    return longest < 3;
  },

  /**
   * The box to ring `quote` with in place. The inside of the pen's loop (at its narrowest wobble, less half the stroke)
   * goes round the whole quote, its corners `corner` points clear and its ends at least `reach` points clear, so no
   * letter at either end is cut. Of the ellipses that fit, the one that grows least, height counting double since it
   * runs into the lines above and below.
   */
  ringBox(quote: MarkRect, reach = 4, corner = 2): MarkRect {
    if (quote.width <= 0 || quote.height <= 0) return quote;
    const halfWidth = quote.width / 2 + corner;
    const halfHeight = quote.height / 2 + corner;
    let best: { cost: number; x: number; y: number } | null = null;
    // (halfWidth / x)² + (halfHeight / y)² = 1: `share` is the corner's part on the vertical axis.
    for (let step = 5; step <= 95; step += 1) {
      const share = step / 100;
      const x = Math.max(halfWidth / Math.sqrt(1 - share), quote.width / 2 + reach);
      const y = halfHeight / Math.sqrt(share);
      const cost = x - quote.width / 2 + 2 * (y - quote.height / 2);
      if (best === null || cost < best.cost) best = { cost, x, y };
    }
    if (!best) return quote;
    // From the inside of the stroke to the loop's centre line at its narrowest wobble, with room for the chords
    // between its samples, then to the box the loop grows its ellipse from.
    const stroke = PenRing.lineWidth / 2 + 0.5;
    const pad = PenRing.ellipse({ x: 0, y: 0, width: 0, height: 0 });
    const radiusX = (best.x + stroke) / narrowestWobble;
    const radiusY = (best.y + stroke) / narrowestWobble;
    const width = Math.max(1, 2 * (radiusX - pad.radiusX));
    const height = Math.max(1, 2 * (radiusY - pad.radiusY));
    return {
      x: quote.x + quote.width / 2 - width / 2,
      y: quote.y + quote.height / 2 - height / 2,
      width,
      height,
    };
  },
};
