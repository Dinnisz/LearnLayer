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

/** How far under an area the page is drawn to find where a table cut at its foot ends, in page points. */
export const footReach = 16;

/**
 * `area` with its foot where the page's drawing ends, read from `grey`: the area drawn with `footReach` more points
 * under it, at `scale` pixels a point. A table whose upright rules run on past the foot is taken down to the line that
 * closes it (BG 2026 I.7 lost it); the top edge of the next question's label, alone at the foot after a blank, is left
 * out (Geografia A 2026 1.3).
 */
export function withSquareFoot(area: Rect, grey: GreyImage, scale: number): Rect {
  const foot = Math.min(grey.height, Math.round(area.height * scale));
  if (grey.width <= 0 || foot <= 0 || scale <= 0) return area;
  const isInk = (row: number, column: number) => grey.pixels[row * grey.width + column]! < inkGrey;
  const inky = (row: number) => {
    for (let column = 0; column < grey.width; column += 1) if (isInk(row, column)) return true;
    return false;
  };
  const down = (rows: number): Rect => {
    const height = rows / scale;
    return { ...area, y: area.y + area.height - height, height };
  };

  // The upright rules crossing the foot: ink in every row of the last 6 points.
  const reach = Math.max(2, Math.round(6 * scale));
  const uprights: number[] = [];
  for (let column = 0; column < grey.width && foot > reach; column += 1) {
    let row = foot - 1;
    while (row >= foot - reach && isInk(row, column)) row -= 1;
    if (row < foot - reach) uprights.push(column);
  }
  const first = uprights[0];
  const last = uprights[uprights.length - 1];
  if (first !== undefined && last !== undefined && last - first > 40 * scale) {
    for (let row = foot; row < grey.height && isInk(row, first) && isInk(row, last); row += 1) {
      let ink = 0;
      for (let column = first; column <= last; column += 1) if (isInk(row, column)) ink += 1;
      if (ink >= (last - first + 1) * 0.95) return down(Math.min(grey.height, row + Math.ceil(2 * scale)));
    }
    return area;
  }

  // What only begins at the foot, or a point under it (its faint edge shows): at most 5 points of it, after a blank.
  const probe = Math.min(grey.height - 1, foot + Math.ceil(scale / 2));
  if (!inky(probe)) return area;
  let top = probe;
  while (top > 0 && inky(top - 1)) top -= 1;
  if (foot - top > 5 * scale) return area;
  let blank = 0;
  while (top - blank > 0 && !inky(top - blank - 1)) blank += 1;
  if (blank < 3 * scale || top <= blank) return area;
  return down(Math.min(foot, top) - Math.min(Math.floor(blank / 2), Math.ceil(2 * scale)));
}
