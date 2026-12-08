// A question's area on its page ends at its last ink, not at the blank paper under it. The text layer does not see a
// figure's drawing, so the area of a question that names a figure runs on down to the page's footer (where its drawing
// may be); drawn on the stage, that blank took half the crop's height and shrank the graph over it (Dinis,
// 2026-12-08, «Reading a Velocity Graph»). The page drawn in grey says where the ink ends.

import type { GreyImage } from "../anywhere/questionRegion";
import type { Rect } from "./page";

/** Darker than this is ink: a figure's light dashed guide lines are too, the paper is not. */
const inkGrey = 225;
/** Room kept under the last ink, in page points. */
const margin = 6;

/**
 * `area` (page points, y up) without the blank rows at its bottom, read from `grey`: the same area drawn at `scale`
 * pixels a point, row 0 at its top. Never taller than it was; unchanged when the blank is less than a line.
 */
export function withoutBlankBelow(area: Rect, grey: GreyImage, scale: number): Rect {
  if (grey.width <= 0 || grey.height <= 0 || scale <= 0) return area;
  let lastInkRow = -1;
  for (let row = grey.height - 1; row >= 0 && lastInkRow < 0; row -= 1) {
    const start = row * grey.width;
    for (let column = 0; column < grey.width; column += 1) {
      if (grey.pixels[start + column]! < inkGrey) {
        lastInkRow = row;
        break;
      }
    }
  }
  if (lastInkRow < 0) return area;
  const inkDepth = (lastInkRow + 1) / scale + margin;
  if (area.height - inkDepth < 12) return area;
  const top = area.y + area.height;
  return { x: area.x, y: top - inkDepth, width: area.width, height: inkDepth };
}
