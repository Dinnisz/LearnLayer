// A window's picture taller than its frame: Preview in full screen hides its toolbar off the screen, but the window's
// picture still holds it on top, ~80 pt the frame hasn't. Every line read in the picture then sat that far lower than on
// screen, and a click read a point that far above where it fell: a click on (a) or (b) opened the whole question
// (Dinis, 2026-12-07, Chemistry test 2 zoomed in, full screen).

/** Pixels of a picture, 4 bytes (BGRA) a pixel. */
export interface FitPicture {
  width: number;
  height: number;
  bgra: Uint8Array;
}

/** Less than this many points of difference is rounding, not a strip. */
const tolerance = 2;

/**
 * `picture` cut to the window's frame (`frameWidth` × `frameHeight` points), and `lines` (in its pixels) moved with
 * it: the rows over the frame's height are a strip above what the screen shows, and are dropped. A picture that
 * fits comes back as it was.
 */
export function fittedPicture<Line extends { rect: { x: number; y: number; width: number; height: number } }>(
  picture: FitPicture,
  lines: readonly Line[],
  frameWidth: number,
  frameHeight: number,
): { picture: FitPicture; lines: Line[] } {
  if (!(frameWidth > 0) || !(frameHeight > 0) || picture.width <= 0) return { picture, lines: [...lines] };
  const scale = picture.width / frameWidth;
  const extra = Math.round(picture.height - frameHeight * scale);
  if (extra <= tolerance * scale || extra >= picture.height) return { picture, lines: [...lines] };
  const height = picture.height - extra;
  return {
    picture: { width: picture.width, height, bgra: picture.bgra.subarray(extra * picture.width * 4) },
    lines: lines
      .filter((line) => line.rect.y + line.rect.height > extra)
      .map((line) => ({ ...line, rect: { ...line.rect, y: line.rect.y - extra } })),
  };
}
