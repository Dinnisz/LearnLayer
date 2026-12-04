// A numbered list the model wrote inside one paragraph («… destacam-se: 1. sensações visuais…; 2. sensações
// auditivas…»): drawn flat, the numbers ran into the sentence (Mac report D, point 2.8). Split, each item gets a line.

/**
 * The paragraph as its lead and its items when it holds an inline list numbered 1, 2, … in order (at least two items,
 * each number after a space, a colon or a semicolon); otherwise the paragraph alone.
 */
export function enumerationLines(paragraph: string): string[] {
  const marks = [...paragraph.matchAll(/(?:^|[\s:;])(\d{1,2})[.)]\s+(?=\S)/gu)];
  // The marks numbered 1, 2, 3… in order, from the first «1.».
  const start = marks.findIndex((mark) => mark[1] === "1");
  if (start === -1) return [paragraph];
  const items: RegExpMatchArray[] = [];
  for (const mark of marks.slice(start)) {
    if (Number(mark[1]) === items.length + 1) items.push(mark);
  }
  if (items.length < 2) return [paragraph];
  const at = (mark: RegExpMatchArray) => mark.index! + (/^[\s:;]/u.test(mark[0]) ? 1 : 0);
  const lines = [paragraph.slice(0, at(items[0]!)).trim()];
  items.forEach((mark, index) => {
    const end = index + 1 < items.length ? at(items[index + 1]!) : paragraph.length;
    lines.push(paragraph.slice(at(mark), end).trim());
  });
  return lines.filter((line) => line !== "");
}
