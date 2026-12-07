// The figure printed beside a question rather than under it: a statement in a column on the left, its graph, solid or
// circuit on the right. A question's area comes from its text, so the stage lifted the words and left the drawing on
// the page, or a sliver of it where a label of the figure («x», «2») stretched the area (Hero practice exam,
// 2026-12-07). The figure is found from the page's own rendering: ink in the band the question's group owns that no
// line of the question explains, with the figure's labels around it.

import { InkMap, type GreyImage } from "../anywhere/questionRegion";
import { linesOf, Rects, type PageText, type Rect } from "../pdf/page";
import type { ExamQuestion } from "./questionDetector";

const { minX, maxX, minY, maxY } = Rects;

/** Smallest figure kept, in points: a drawing, not a rule or a bullet. */
const minSide = 36;
/** How far a label may stand from its figure, in points («x» under an axis, a caption above a plot). */
const labelReach = 30;
/** A label is short: «z = 4 − x² − y²», «(1, 1, 2)», «R₁ = 4 Ω», never a line of the statement. */
const labelLength = 24;
/** Room round each line of text, in points: a glyph's ink reaches a little past its box. */
const textPadding = 2;

export const FigureBeside = {
  /**
   * The part of the page a question's group owns: from just above its first line down to the next group's first line
   * (or the page's foot), across the whole page. Null for a question with no bounds.
   */
  band(question: ExamQuestion, others: readonly ExamQuestion[], page: PageText): Rect | null {
    const own = question.groupBounds ?? question.bounds;
    if (Rects.isEmpty(own)) return null;
    const media = page.mediaBox;
    const groupOf = (other: ExamQuestion) => other.groupBounds ?? other.bounds;
    const below = others
      .filter((other) => other.group !== question.group && !Rects.isEmpty(groupOf(other)))
      .map((other) => maxY(groupOf(other)))
      .filter((top) => top < minY(own) + 1);
    const above = others
      .filter((other) => other.group !== question.group && !Rects.isEmpty(groupOf(other)))
      .map((other) => minY(groupOf(other)))
      .filter((bottom) => bottom > maxY(own) - 1);
    const top = Math.min(maxY(own) + 8, above.length > 0 ? Math.min(...above) : maxY(media));
    const bottom = below.length > 0 ? Math.max(...below) + 4 : minY(media);
    if (top - bottom < minSide) return null;
    return { x: minX(media), y: bottom, width: media.width, height: top - bottom };
  },

  /**
   * The figures in `band` (rendered as `grey` at `scale` pixels per point, row 0 at its top), in page points: ink no
   * line of text explains, at least `minSide` points both ways, grown over the short labels on and next to it.
   */
  figures(band: Rect, page: PageText, grey: GreyImage, scale: number): Rect[] {
    const ink = InkMap.of(grey);
    if (!ink) return [];
    const lines = linesOf(page, 0, page.text.length).filter(
      (line) => line.text.trim() !== "" && Rects.intersection(line.bounds, band) !== null,
    );
    const toPixels = (rect: Rect): Rect => ({
      x: (rect.x - band.x - textPadding) * scale,
      y: (maxY(band) - maxY(rect) - textPadding) * scale,
      width: (rect.width + 2 * textPadding) * scale,
      height: (rect.height + 2 * textPadding) * scale,
    });
    const toPage = (rect: Rect): Rect => ({
      x: band.x + rect.x / scale,
      y: maxY(band) - (rect.y + rect.height) / scale,
      width: rect.width / scale,
      height: rect.height / scale,
    });
    const found = ink
      .figures(
        { x: 0, y: 0, width: grey.width, height: grey.height },
        lines.map((line) => toPixels(line.bounds)),
      )
      .map(toPage)
      .filter((figure) => figure.width >= minSide && figure.height >= minSide);
    const labels = lines.filter((line) => line.text.trim().length <= labelLength);
    return mergedOverlapping(found.map((figure) => withLabels(figure, labels)));
  },

  /**
   * What of `figures` the stage shows apart from the question's crops: a figure beside them, mostly outside each crop's
   * width. One under or over the text, which a crop holds all or most of, stays in the crop as before.
   */
  shownApart(figures: readonly Rect[], crops: readonly Rect[]): Rect[] {
    return figures.filter((figure) =>
      crops.every(
        (crop) => Math.min(maxX(crop), maxX(figure)) - Math.max(minX(crop), minX(figure)) < 0.5 * figure.width,
      ),
    );
  },

  /**
   * The figures that are the question's group's: level with its text, and on no other question's area (a page in two
   * columns has the other column's questions, and their figures, in the same band).
   */
  ofGroup(figures: readonly Rect[], question: ExamQuestion, others: readonly ExamQuestion[]): Rect[] {
    const own = question.groupBounds ?? question.bounds;
    const elsewhere = others
      .filter((other) => other.group !== question.group)
      .map((other) => other.groupBounds ?? other.bounds)
      .filter((rect) => !Rects.isEmpty(rect));
    return figures.filter(
      (figure) =>
        Math.min(maxY(figure), maxY(own)) - Math.max(minY(figure), minY(own)) > 0.3 * figure.height &&
        !elsewhere.some((rect) => Rects.intersection(Rects.inset(rect, 2, 2), figure) !== null),
    );
  },

  /**
   * A crop without the figure it runs into: a statement's area ends where a figure beside it starts (a label of the
   * figure read as the statement's last word stretched it there). A figure under or over the crop's text is left.
   */
  withoutFigure(crop: Rect, figures: readonly Rect[]): Rect {
    let right = maxX(crop);
    for (const figure of figures) {
      if (!Rects.intersection(figure, crop)) continue;
      // Beside: it starts right of the crop's middle and does not reach back over its left half.
      if (minX(figure) > crop.x + crop.width / 2) right = Math.min(right, minX(figure) - 2);
    }
    return right < maxX(crop) ? { ...crop, width: Math.max(1, right - crop.x) } : crop;
  },

  /** Room between the question's text and the figure shown beside it, in page points. */
  gap: 16,

  /**
   * The question and its figures side by side, as the page prints them (Dinis, 2026-12-07: the figure under the text
   * took the room the solution needs below): how wide and tall the pair is, in page points. The figures stack in their
   * own column, right of the text.
   */
  sideBySide(textSpan: number, textHeight: number, figures: readonly Rect[]): { span: number; height: number } {
    if (figures.length === 0) return { span: textSpan, height: textHeight };
    const figureSpan = Math.max(...figures.map((figure) => figure.width));
    const figureHeight = figures.reduce((sum, figure) => sum + figure.height, 0);
    return { span: textSpan + FigureBeside.gap + figureSpan, height: Math.max(textHeight, figureHeight) };
  },

  /**
   * Whether the figures go beside the text rather than under it: beside, unless the column is so narrow that the text
   * would shrink to under `keep` of the size it has with the figures under it.
   */
  fitsBeside(besideScale: number, underScale: number, keep = 0.85): boolean {
    return besideScale >= underScale * keep;
  },
};

const contains = (outer: Rect, inner: Rect) =>
  minX(inner) >= minX(outer) - 1 &&
  maxX(inner) <= maxX(outer) + 1 &&
  minY(inner) >= minY(outer) - 1 &&
  maxY(inner) <= maxY(outer) + 1;

/** The figure grown over every short line that touches it or stands within `labelReach`, until none is left. */
function withLabels(figure: Rect, labels: readonly { bounds: Rect }[]): Rect {
  let grown = figure;
  let changed = true;
  while (changed) {
    changed = false;
    const reach = Rects.inset(grown, -labelReach, -labelReach);
    for (const label of labels) {
      if (!Rects.intersection(label.bounds, reach) || contains(grown, label.bounds)) continue;
      grown = Rects.union(grown, label.bounds)!;
      changed = true;
    }
  }
  return Rects.inset(grown, -3, -3);
}

/** Figures that overlap once grown, as one. */
function mergedOverlapping(figures: readonly Rect[]): Rect[] {
  const out: Rect[] = [];
  for (const figure of figures) {
    let merged = figure;
    for (let index = out.length - 1; index >= 0; index -= 1) {
      if (Rects.intersection(out[index]!, merged)) {
        merged = Rects.union(out[index]!, merged)!;
        out.splice(index, 1);
      }
    }
    out.push(merged);
  }
  return out;
}
