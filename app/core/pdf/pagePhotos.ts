// A photograph or a map on a page keeps its own colours on the stage. `PageInk` reads ink on paper: the satellite
// picture of Geografia A 2026 question 2 came out as white blots, and the black ground of the spectrum of Física e
// Química A 2026 1.1 came out white (Dinis, 2026-12-31). A drawing stored as a picture (a scanned formula, a chart on
// white) is ink on paper and is recoloured as before.

import type { Rect } from "./page";

/** The smallest side of such a picture, in pixels: an icon stays ink. */
const minSide = 48;

/**
 * The boxes of the pictures pdf.js drew (`RenderTask.imageCoordinates`: three corners each, as fractions of the canvas),
 * in whole pixels inside a canvas of `width` × `height`.
 */
export function pictureBoxes(corners: ArrayLike<number> | null, width: number, height: number): Rect[] {
  const boxes: Rect[] = [];
  for (let at = 0; corners && at + 5 < corners.length; at += 6) {
    const [ax, ay, bx, by, cx, cy] = Array.from({ length: 6 }, (_, index) => corners[at + index]!) as [
      number,
      number,
      number,
      number,
      number,
      number,
    ];
    // The fourth corner closes the parallelogram.
    const xs = [ax, bx, cx, bx + cx - ax].map((x) => x * width);
    const ys = [ay, by, cy, by + cy - ay].map((y) => y * height);
    const left = Math.max(0, Math.round(Math.min(...xs)));
    const top = Math.max(0, Math.round(Math.min(...ys)));
    const right = Math.min(width, Math.round(Math.max(...xs)));
    const bottom = Math.min(height, Math.round(Math.max(...ys)));
    if (right - left >= minSide && bottom - top >= minSide)
      boxes.push({ x: left, y: top, width: right - left, height: bottom - top });
  }
  return boxes;
}

/**
 * Whether a picture's pixels (RGBA) keep their own colours: little of it is bare paper (a photograph, a map, a
 * spectrum on black), or it has many colours beside its paper (a relief map with charts round it). A formula or a chart
 * on white is mostly paper and few colours. Measured on the 26 pictures of the exams of 2026 (docs/DECISOES.md).
 */
export function keepsColours(data: Uint8ClampedArray): boolean {
  const { paper, common } = pictureColours(data);
  return paper < 0.4 || (paper < 0.6 && common < 0.6);
}

/** The share of `data` that is bare paper, and the share of the rest its eight commonest colours take. */
export function pictureColours(data: Uint8ClampedArray): { paper: number; common: number } {
  const counts = new Map<number, number>();
  let pixels = 0;
  let paper = 0;
  // Every pixel of a small picture, a few tens of thousands of a large one.
  const step = 4 * Math.max(1, Math.floor(data.length / 4 / 40_000));
  for (let at = 0; at + 3 < data.length; at += step) {
    pixels += 1;
    const [r, g, b] = [data[at]!, data[at + 1]!, data[at + 2]!];
    if (data[at + 3]! < 128 || Math.min(r, g, b) > 236) {
      paper += 1;
      continue;
    }
    const key = ((r >> 4) << 8) | ((g >> 4) << 4) | (b >> 4);
    counts.set(key, (counts.get(key) ?? 0) + 1);
  }
  const drawn = pixels - paper;
  if (drawn === 0) return { paper: 1, common: 1 };
  const commonest = [...counts.values()].sort((a, b) => b - a).slice(0, 8);
  return { paper: paper / pixels, common: commonest.reduce((sum, count) => sum + count, 0) / drawn };
}

/** The clear parts of a picture (RGBA, in place) on white: its black legend is printed on the paper, not on the stage. */
export function onPaper(data: Uint8ClampedArray): void {
  for (let at = 0; at + 3 < data.length; at += 4) {
    const alpha = data[at + 3]! / 255;
    if (alpha === 1) continue;
    for (let channel = at; channel < at + 3; channel += 1)
      data[channel] = Math.round(data[channel]! * alpha + 255 * (1 - alpha));
    data[at + 3] = 255;
  }
}
