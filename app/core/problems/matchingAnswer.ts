// An answer that pairs blanks with numbers: «(a) -- (3); (b) -- (2); (c) -- (3); (d) -- (1)», as a History item with
// gaps to fill (História A 2026, II.1) is answered. «Let me try» said «no formula to check» and had no place for the
// numbers (review of 2026-11-23, B22). Here the expected pairs are read from the answer, and a student's «3 2 3 1» or
// «a3 b2 c3 d1» compared with them.

/** The answer's pairs in order, blank → number; null unless it pairs two blanks or more. */
export function matchingPairs(answer: string): { blank: string; choice: string }[] | null {
  const pairs = Array.from(
    answer.matchAll(/\(\s*([a-h])\s*\)\s*(?:--|[-–—:→=]|\s)\s*\(?\s*(\d{1,2})\s*\)?/giu),
    (match) => ({ blank: match[1]!.toLowerCase(), choice: match[2]! }),
  );
  if (pairs.length < 2) return null;
  // Each blank once: a repeated one is not a pairing.
  if (new Set(pairs.map((pair) => pair.blank)).size !== pairs.length) return null;
  return pairs;
}

/** The numbers a student gave, by blank: «3 2 3 1» in the blanks' order, or «a3, b-2, (c) 3, d1». Null if unreadable. */
export function typedPairs(typed: string, blanks: readonly string[]): Map<string, string> | null {
  const named = Array.from(typed.matchAll(/\(?\s*([a-h])\s*\)?\s*[-–—:=→]?\s*(\d{1,2})/giu));
  if (named.length > 0) {
    const map = new Map<string, string>();
    for (const match of named) map.set(match[1]!.toLowerCase(), match[2]!);
    return map;
  }
  const numbers = typed.match(/\d{1,2}/gu) ?? [];
  if (numbers.length !== blanks.length) return null;
  return new Map(blanks.map((blank, index) => [blank, numbers[index]!]));
}

/** Whether every blank has its number, some of them do, or one is wrong. */
export function compareMatching(
  expected: readonly { blank: string; choice: string }[],
  given: ReadonlyMap<string, string>,
): "matches" | "partial" | "differs" {
  let right = 0;
  for (const pair of expected) {
    const choice = given.get(pair.blank);
    if (choice === undefined) continue;
    if (choice !== pair.choice) return "differs";
    right += 1;
  }
  return right === expected.length ? "matches" : right > 0 ? "partial" : "differs";
}

/** «(a) -- (3)»: a double hyphen between words or numbers set as the dash it stands for. */
export function typographicDashes(text: string): string {
  return text.replace(/(\S)\s+--\s+(\S)/gu, "$1 – $2");
}

/**
 * The options a matching item prints for each blank, in the blanks' order: a table «(a) (b) (c) (d)» over columns of
 * «(1) fecundidade (2) natalidade (3) mortalidade», each column numbering from 1 again. Null unless there are as many
 * columns as blanks.
 */
export function optionColumns(question: string, blanks: readonly string[]): Map<string, Map<string, string>> | null {
  const columns: Map<string, string>[] = [];
  for (const line of question.split("\n")) {
    const option = /^\s*\((\d{1,2})\)\s+(\S.*?)\s*$/u.exec(line);
    if (!option) continue;
    if (option[1] === "1" || columns.length === 0) columns.push(new Map());
    columns[columns.length - 1]!.set(option[1]!, option[2]!);
  }
  if (columns.length !== blanks.length) return null;
  return new Map(blanks.map((blank, index) => [blank, columns[index]!]));
}

/** «(a) 3, mortalidade; (b) 2, explosão demográfica…»: each blank with its number and the option's words. */
export function matchingAnswerText(
  pairs: readonly { blank: string; choice: string }[],
  words: ReadonlyMap<string, ReadonlyMap<string, string>>,
): string | null {
  const parts = pairs.map((pair) => {
    const word = words.get(pair.blank)?.get(pair.choice);
    return word ? `(${pair.blank}) ${pair.choice}, ${word}` : null;
  });
  return parts.every((part) => part !== null) ? parts.join("; ") : null;
}
