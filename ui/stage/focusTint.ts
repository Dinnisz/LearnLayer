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
