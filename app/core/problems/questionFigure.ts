// Whether a question has a figure: what sends it to the figure model (Gemini), apart from whether its picture goes with
// it. A maths question whose PDF text garbled («e−sπ s(s2 + 4)») goes with its picture so the model reads s², but it
// has no figure, so it goes to Haiku with thinking, the maths model, at an eighth of Gemini's price (Dinis, 2026-11-24;
// a Windows decision, the Swift app sends every picture to Gemini).

import { InkMap, type GreyImage } from "../anywhere/questionRegion";
import { linesOf, Rects, type PageText, type Rect } from "../pdf/page";
import type { ExamQuestion } from "./questionDetector";
import { QuestionPages } from "./questionPages";

/** Room round each line of text, in points: a glyph's ink reaches a little past its box (italics, accents). */
const textPadding = 2;

/** Ink this size (points, 4-point cells) is a formula or a drawing: a lone rule or a glyph's tail stays under it. */
const smallestInk = { width: 8, height: 8, cells: 3 };

export const QuestionFigure = {
  /**
   * Blocks of ink in a page region that are not text (a graph, a circuit, a table's rules), in the picture's pixels.
   * `grey` is the region rendered at `scale` pixels per point, row 0 at its top; the page's text lines are left out.
   * The ink map's sizes are in points, so the region is best rendered at scale 1.
   */
  inkFigures(
    grey: GreyImage,
    region: Rect,
    page: PageText,
    scale: number,
    minimum?: { width: number; height: number; cells: number },
  ): Rect[] {
    const ink = InkMap.of(grey);
    if (!ink) return [];
    const text = linesOf(page, 0, page.text.length)
      .filter((line) => line.text.trim() !== "" && Rects.intersection(line.bounds, region) !== null)
      .map((line) => ({
        x: (line.bounds.x - region.x - textPadding) * scale,
        y: (region.y + region.height - (line.bounds.y + line.bounds.height) - textPadding) * scale,
        width: (line.bounds.width + 2 * textPadding) * scale,
        height: (line.bounds.height + 2 * textPadding) * scale,
      }));
    return ink.figures({ x: 0, y: 0, width: grey.width, height: grey.height }, text, minimum);
  },

  /**
   * The question's own area (`grey`, rendered at `scale` from `region`, its area on the page) holds ink that is not
   * text, as small as a formula: an equation pasted as a picture beside «Resolve a equação», the options of a multiple
   * choice set as images. Its text then does not say all of it, though its words look complete (overnight test of
   * 2026-12-12: «a equação perdeu-se na leitura do PDF» in the Word worksheet and the trigonometry quiz).
   */
  hasInkBeyondText(grey: GreyImage, region: Rect, page: PageText, scale: number): boolean {
    return QuestionFigure.inkFigures(grey, region, page, scale, smallestInk).length > 0;
  },

  /**
   * A question's area stretched right over ink beside its lines that is not text: a formula pasted as a picture after
   * «3. Resolve a equação» (Word sets it on the line, right of the words) was outside the area, so the crop and the
   * request held only the words (overnight test of 2026-12-12, worksheet 26). `strip` is the area's rows out to the
   * page's margin, rendered in `grey` at `scale`. Never over text: words beside the area on its rows (another column,
   * options set apart) leave it as it is.
   */
  withInkBeside(area: Rect, strip: Rect, grey: GreyImage, page: PageText, scale: number): Rect {
    const right = Rects.maxX(area);
    const onRows = (box: Rect) => Rects.minY(box) < Rects.maxY(area) && Rects.maxY(box) > Rects.minY(area);
    const textBeside = linesOf(page, 0, page.text.length).some(
      (line) => line.text.trim() !== "" && Rects.minX(line.bounds) > right + 4 && onRows(line.bounds),
    );
    if (textBeside) return area;
    const beside = QuestionFigure.inkFigures(grey, strip, page, scale, smallestInk)
      .map((block) => ({
        x: strip.x + block.x / scale,
        y: strip.y + strip.height - (block.y + block.height) / scale,
        width: block.width / scale,
        height: block.height / scale,
      }))
      .filter((block) => Rects.minX(block) >= right - 2 && Rects.minX(block) <= right + 120 && onRows(block));
    if (beside.length === 0) return area;
    const end = Math.min(Rects.maxX(strip), Math.max(...beside.map(Rects.maxX)) + 4);
    return { ...area, width: end - area.x };
  },

  /**
   * Where to look for a figure: the question's own area on its page (`QuestionPages.ownArea`), within the region
   * rendered; the whole region when its bounds weren't found. In the region's pixels at `scale`.
   */
  searchArea(question: ExamQuestion, region: Rect, scale: number): Rect | null {
    const own = QuestionPages.ownArea(question);
    const area = own ? Rects.intersection(own, region) : region;
    if (!area) return null;
    return {
      x: (area.x - region.x) * scale,
      y: (region.y + region.height - (area.y + area.height)) * scale,
      width: area.width * scale,
      height: area.height * scale,
    };
  },

  /**
   * The question has a figure: its words name one (or material goes with it), or its own area has ink that is not
   * text. `grey` is the rendered `region` (null when it couldn't be rendered: then a picture sent counts as a figure,
   * as before).
   */
  hasFigure(input: {
    question: ExamQuestion;
    pages: readonly PageText[];
    page: PageText;
    region: Rect;
    grey: GreyImage | null;
    scale: number;
  }): boolean {
    if (QuestionPages.namesFigure(input.question, input.pages)) return true;
    if (!input.grey) return true;
    const area = QuestionFigure.searchArea(input.question, input.region, input.scale);
    if (!area) return false;
    return QuestionFigure.inkFigures(input.grey, input.region, input.page, input.scale).some(
      (figure) => Rects.intersection(figure, area) !== null,
    );
  },
};
