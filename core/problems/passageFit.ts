// The size a text answer's source is set at in its column, so each line of the exam stays one line (Mac report D,
// point 2.6): 15 px when it fits, smaller to fit, never under 12 px; under that the lines wrap.

export const PassageFit = {
  largest: 15,
  smallest: 12,

  /** `longest`: the widest line's width at 15 px; `available`: the column's width for the text. */
  size(longest: number, available: number): { size: number; wraps: boolean } {
    if (longest <= 0 || available <= 0) return { size: PassageFit.largest, wraps: true };
    const size = Math.min(PassageFit.largest, (PassageFit.largest * available) / longest);
    if (size < PassageFit.smallest) return { size: PassageFit.smallest, wraps: true };
    return { size: Math.floor(size * 10) / 10, wraps: false };
  },
};
