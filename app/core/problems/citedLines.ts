// The lines of the excerpt a reading question points at: «linhas 27 a 38», «ll. 11-16 e 23-27», «l. 12», «versos 5 a 8»,
// «lines 3-5». A hint on Português Q3 (lines 27–38) spoke of «the quoted expressions» with no excerpt in sight
// (review of 2026-11-23, P9): the hint shows those lines.

export interface LineRange {
  from: number;
  to: number;
}

const word = String.raw`(?:linhas?|ll?\.|versos?|vv?\.|lines?)`;
const range = String.raw`(\d{1,3})(?:\s*(?:a|-|–|to|até)\s*(\d{1,3}))?`;
const cited = new RegExp(String.raw`\b${word}\s*${range}((?:\s*(?:,|e|and)\s*${range})*)`, "giu");

/** The ranges `question` cites, in order; empty when it names no lines. */
export function citedLines(question: string): LineRange[] {
  const found: LineRange[] = [];
  for (const match of question.matchAll(cited)) {
    const ranges = [
      `${match[1]}${match[2] ? `-${match[2]}` : ""}`,
      ...(match[3] ?? "").split(/\s*(?:,|\be\b|\band\b)\s*/u),
    ];
    for (const piece of ranges) {
      const numbers = /(\d{1,3})(?:\s*(?:a|-|–|to|até)\s*(\d{1,3}))?/u.exec(piece);
      if (!numbers) continue;
      const from = Number(numbers[1]);
      const to = numbers[2] ? Number(numbers[2]) : from;
      if (to >= from && to - from < 80) found.push({ from, to });
    }
  }
  return found;
}

/** Whether line `number` is in one of `ranges`. */
export function inRanges(number: number, ranges: readonly LineRange[]): boolean {
  return ranges.some((range) => number >= range.from && number <= range.to);
}
