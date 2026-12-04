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

export const QuestionFigure = {
  /**
   * Blocks of ink in a page region that are not text (a graph, a circuit, a table's rules), in the picture's pixels.
   * `grey` is the region rendered at `scale` pixels per point, row 0 at its top; the page's text lines are left out.
   * The ink map's sizes are in points, so the region is best rendered at scale 1.
   */
  inkFigures(grey: GreyImage, region: Rect, page: PageText, scale: number): Rect[] {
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
    return ink.figures({ x: 0, y: 0, width: grey.width, height: grey.height }, text);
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
