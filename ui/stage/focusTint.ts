// A step's spot on the question (its `focus`) is coloured blue where it stands when it is on printed words or a formula,
// not ringed: a ring round «w = …» on the statement ran through its letters (Dinis, 2026-11-24: colour, not rings,
// where it can be done). A spot on a figure, where there is no text to colour, keeps its ring.

export interface Box {
  x: number;
  y: number;
  width: number;
  height: number;
}

const area = (box: Box) => Math.max(0, box.width) * Math.max(0, box.height);

function intersection(a: Box, b: Box): Box | null {
  const x = Math.max(a.x, b.x);
  const y = Math.max(a.y, b.y);
  const right = Math.min(a.x + a.width, b.x + b.width);
  const bottom = Math.min(a.y + a.height, b.y + b.height);
  return right > x && bottom > y ? { x, y, width: right - x, height: bottom - y } : null;
}

/** The box round all of these (they are not empty). */
export function boxAround(boxes: readonly Box[]): Box {
  const left = Math.min(...boxes.map((box) => box.x));
  const top = Math.min(...boxes.map((box) => box.y));
  const right = Math.max(...boxes.map((box) => box.x + box.width));
  const bottom = Math.max(...boxes.map((box) => box.y + box.height));
  return { x: left, y: top, width: right - left, height: bottom - top };
}

/**
 * The text a step's spot is on, to be coloured, or null when it is a figure's spot (keeps its ring). The model's spot
 * has room round what it names: «w = (−√3 + i³⁷)/(2e^…)» of MatA 2026 item 11 filled a third of its box, the rest blank
 * (live test 2026-11-24). So the pieces of text inside it (cut to it) are taken together: they are words or a formula
 * when their own box is mostly text and at least a quarter of the spot. A figure's labels are scattered over it (their
 * box mostly drawing), and a lone label in a corner is a small share of the spot.
 */
export function textInSpot(spot: Box, lines: readonly Box[] | null): Box[] | null {
  if (!lines || area(spot) <= 0) return null;
  const pieces = lines.map((line) => intersection(spot, line)).filter((box): box is Box => box !== null);
  if (pieces.length === 0) return null;
  const union = boxAround(pieces);
  // Pieces of a formula overlap (a fraction's bar line and its numerator): their sum is capped at their box.
  const text = Math.min(
    area(union),
    pieces.reduce((sum, box) => sum + area(box), 0),
  );
  if (text < 0.5 * area(union) || area(union) < 0.25 * area(spot)) return null;
  return pieces;
}

/** The crop's ink, in its own pixels: true where a letter or a line is drawn. */
export interface InkMap {
  width: number;
  height: number;
  at(x: number, y: number): boolean;
}

/** A bracket's stroke: a run of ink, taller than a line of text, in a few neighbouring columns. */
interface Stroke {
  left: number;
  right: number;
  top: number;
  bottom: number;
  /** A pixel of its ink: the middle of its longest run. */
  seed: { x: number; y: number };
}

/** The tall strokes (a matrix's brackets, a big parenthesis) in `area`: runs at least `tall` high, gaps of 2 px kept. */
function tallStrokes(ink: InkMap, area: Box, tall: number): Stroke[] {
  const strokes: Stroke[] = [];
  const top = Math.max(0, Math.floor(area.y));
  const bottom = Math.min(ink.height, Math.ceil(area.y + area.height));
  const left = Math.max(0, Math.floor(area.x));
  const right = Math.min(ink.width, Math.ceil(area.x + area.width));
  for (let x = left; x < right; x += 1) {
    // The longest run of ink down this column, across gaps of up to 2 px (a bracket built of pieces).
    let best: { top: number; bottom: number } | null = null;
    let start = -1;
    let last = -10;
    for (let y = top; y < bottom; y += 1) {
      if (!ink.at(x, y)) continue;
      if (y - last > 3) start = y;
      last = y;
      if (!best || last + 1 - start > best.bottom - best.top) best = { top: start, bottom: last + 1 };
    }
    if (!best || best.bottom - best.top < tall) continue;
    const previous = strokes[strokes.length - 1];
    const seed = { x, y: Math.floor((best.top + best.bottom) / 2) };
    // The middle of a run can fall in a gap between a bracket's pieces: its top is always ink.
    if (!ink.at(seed.x, seed.y)) seed.y = best.top;
    if (previous && x - previous.right <= 2) {
      if (best.bottom - best.top > previous.bottom - previous.top) previous.seed = seed;
      previous.right = x + 1;
      previous.top = Math.min(previous.top, best.top);
      previous.bottom = Math.max(previous.bottom, best.bottom);
    } else strokes.push({ left: x, right: x + 1, top: best.top, bottom: best.bottom, seed });
  }
  return strokes;
}

/**
 * The matrix (or another block between tall brackets) the coloured spot cuts through, grown to its brackets. The
 * model's spot on «matriz B» covered two of its three columns, so only those turned blue and the brackets stayed
 * white (live test 2026-11-25). `lineHeight` is a line of text's height: a bracket is taller than 1.5 of it. Null when
 * no pair of brackets of one size frames most of the spot.
 */
export function bracketedBlock(spot: Box, ink: InkMap, lineHeight: number): Box | null {
  if (lineHeight <= 0 || area(spot) <= 0) return null;
  const search = {
    x: spot.x - Math.max(0.75 * spot.width, 2 * lineHeight),
    y: spot.y - 1.5 * lineHeight,
    width: spot.width + 2 * Math.max(0.75 * spot.width, 2 * lineHeight),
    height: spot.height + 3 * lineHeight,
  };
  const strokes = tallStrokes(ink, search, 1.5 * lineHeight);
  let best: { box: Box; score: number; opening: Stroke; closing: Stroke } | null = null;
  for (const [index, opening] of strokes.entries()) {
    for (const closing of strokes.slice(index + 1)) {
      const heights = [opening.bottom - opening.top, closing.bottom - closing.top];
      if (Math.max(...heights) > 1.4 * Math.min(...heights)) continue;
      const shared = Math.min(opening.bottom, closing.bottom) - Math.max(opening.top, closing.top);
      if (shared < 0.7 * Math.min(...heights)) continue;
      const box = {
        x: opening.left,
        y: Math.min(opening.top, closing.top),
        width: closing.right - opening.left,
        height: Math.max(opening.bottom, closing.bottom) - Math.min(opening.top, closing.top),
      };
      // How well the pair's columns match the spot's: their overlap over their union.
      const overlap = Math.min(box.x + box.width, spot.x + spot.width) - Math.max(box.x, spot.x);
      const union = Math.max(box.x + box.width, spot.x + spot.width) - Math.min(box.x, spot.x);
      const score = overlap / union;
      if (score >= 0.4 && (!best || score > best.score)) best = { box, score, opening, closing };
    }
  }
  if (!best) return null;
  // The brackets' whole shapes: a round bracket's straight run is only its middle, its ends curve above and below it.
  const all = boxAround([
    best.box,
    shapeAround(ink, best.opening.seed.x, best.opening.seed.y, search),
    shapeAround(ink, best.closing.seed.x, best.closing.seed.y, search),
  ]);
  return { x: all.x - 1, y: all.y - 1, width: all.width + 2, height: all.height + 2 };
}

/**
 * The box of the stroke of ink that has a pixel at (`x`, `y`) or just next to it: its pixels joined across gaps of
 * up to 2 px (a bracket set from pieces), inside `area`.
 */
function shapeAround(ink: InkMap, x: number, y: number, area: Box): Box {
  const left = Math.max(0, Math.floor(area.x));
  const top = Math.max(0, Math.floor(area.y));
  const right = Math.min(ink.width, Math.ceil(area.x + area.width));
  const bottom = Math.min(ink.height, Math.ceil(area.y + area.height));
  const seen = new Set<number>();
  const queue: [number, number][] = [];
  const visit = (px: number, py: number) => {
    if (px < left || px >= right || py < top || py >= bottom) return;
    const key = py * ink.width + px;
    if (seen.has(key) || !ink.at(px, py)) return;
    seen.add(key);
    queue.push([px, py]);
  };
  for (let dy = -1; dy <= 1; dy += 1) for (let dx = -1; dx <= 1; dx += 1) visit(x + dx, y + dy);
  let minX = x;
  let maxX = x;
  let minY = y;
  let maxY = y;
  // A bracket is a few thousand pixels at most; a cap keeps a spot on a drawing from walking all of it.
  while (queue.length > 0 && seen.size < 40000) {
    const [px, py] = queue.pop()!;
    minX = Math.min(minX, px);
    maxX = Math.max(maxX, px);
    minY = Math.min(minY, py);
    maxY = Math.max(maxY, py);
    for (let dy = -2; dy <= 2; dy += 1)
      for (let dx = -2; dx <= 2; dx += 1) if (dx !== 0 || dy !== 0) visit(px + dx, py + dy);
  }
  return { x: minX, y: minY, width: maxX + 1 - minX, height: maxY + 1 - minY };
}
