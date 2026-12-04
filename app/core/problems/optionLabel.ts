// Where an option's label («(B)», «B.») is printed in a question's area: the one ring the stage still draws round the
// right option of a multiple-choice item. Only a label that starts its line counts, so a «B)» inside the statement's
// words («os pontos A e B)») is never ringed (Dinis, 2026-11-24: precision where a ring is kept).

import { linesOf, Rects, type PageText, type Rect } from "../pdf/page";

export function optionLabelBox(page: PageText, letter: string, area: Rect): Rect | null {
  const pattern = new RegExp(String.raw`(^|\n|\s{2,})(\(${letter}\)|${letter}[.)])(?=\s)`, "gu");
  for (const match of page.text.matchAll(pattern)) {
    const start = match.index + match[1]!.length;
    const lines = linesOf(page, start, match[2]!.length);
    if (lines.length !== 1) continue;
    const box = lines[0]!.bounds;
    const centre = { x: box.x + box.width / 2, y: box.y + box.height / 2 };
    if (Rects.contains(area, centre)) return box;
  }
  return null;
}
