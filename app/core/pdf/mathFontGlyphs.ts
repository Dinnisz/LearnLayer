// The IAVE's maths is set in MathMagic fonts whose glyphs carry no Unicode: «]−∞, 3[» reaches the text layer as
// «@ - 3, 3 6», «(0, 6, 4)» as «]0, 6, 4g». The page draws them right; what the app reads, sends and gives to the
// screen reader did not (Codex report, P5). Each font's glyphs, read off the exams beside their printed form.

import type { TextContentItem, TextRun } from "./pdfjsText";

/** Glyph → character, by the font's name without its subset tag («PGVROK+MMVariableB» → «MMVariableB»). */
const glyphs: Record<string, Record<string, string>> = {
  // Round brackets, two sizes: «]0, 6, 4g», «^x, y, zh».
  MMVariableA: { "]": "(", g: ")", "^": "(", h: ")" },
  // Interval brackets, as Portugal writes them: «@ - 3, 3 6» is ]−∞, 3[.
  MMVariableB: { "@": "]", "6": "[" },
  MMEtc: { "3": "∞" },
  // «se x#3», «k ! R».
  MMRelation: { "#": "≤", "!": "∈" },
  MMaFermat: { R: "ℝ" },
};

const fontTable = (name: string | null | undefined): Record<string, string> | null => {
  if (!name) return null;
  const bare = name.replace(/^[A-Z]{6}\+/, "").replace(/-Regular$/, "");
  return glyphs[bare] ?? null;
};

const isRun = (item: TextContentItem): item is TextRun & { fontName?: string } =>
  typeof (item as TextRun).str === "string";

/** Whether any run may be in one of these fonts: only then is the page's font list worth reading. */
export function mayHaveMathFonts(items: readonly TextContentItem[]): boolean {
  return items.some((item) => isRun(item) && item.str.trim() !== "" && /^[\s@6\]g^h#!R3]+$/.test(item.str));
}

/**
 * The runs with these fonts' glyphs as the characters they draw, and each line that holds one put in order across
 * the page: the fonts' runs come in the stream after the line's text («, 3» before the «∞» left of it).
 */
export function withMathFontGlyphs(
  items: readonly TextContentItem[],
  fontOf: (fontName: string) => string | null,
): TextContentItem[] {
  const out: TextContentItem[] = [];
  let line: { item: TextContentItem; x: number; math: boolean }[] = [];
  let baseline: number | null = null;
  let size = 10;
  const flush = () => {
    if (line.some((entry) => entry.math)) {
      line.sort((a, b) => a.x - b.x);
      // One line, read as one: its runs on the line's baseline, so a bracket a little lower doesn't break it.
      const on = baseline;
      const ended = line.some((entry) => isRun(entry.item) && entry.item.hasEOL === true);
      if (on !== null)
        line = line.map((entry, index) => {
          if (!isRun(entry.item)) return entry;
          const transform = [...entry.item.transform];
          transform[5] = on;
          // The line ends after its last run, wherever the stream ended it.
          const hasEOL = index === line.length - 1 && ended;
          return { ...entry, item: { ...entry.item, transform, hasEOL } };
        });
    }
    out.push(...line.map((entry) => entry.item));
    line = [];
    baseline = null;
  };
  for (const item of items) {
    if (!isRun(item)) {
      flush();
      out.push(item);
      continue;
    }
    const [a = 1, b = 0, , d = 1, x = 0, y = 0] = item.transform;
    const runSize = Math.hypot(a, b) || Math.abs(d) || 10;
    if (baseline !== null && item.str.trim() !== "" && Math.abs(y - baseline) > size * 0.5) flush();
    const table = fontTable(item.fontName ? fontOf(item.fontName) : null);
    let run: TextContentItem = item;
    if (table) {
      const mapped = Array.from(item.str, (character) => table[character] ?? character).join("");
      run = { ...item, str: mapped };
    }
    if (item.str.trim() !== "") {
      if (baseline === null) {
        baseline = y;
        size = runSize;
      }
    }
    line.push({ item: run, x, math: table !== null && item.str.trim() !== "" });
    if (item.hasEOL) flush();
  }
  flush();
  return out;
}

/** A pdf.js page's text items with the maths fonts read; the font list is read only on a page that may need it. */
export async function pageTextItems(page: {
  getTextContent(): Promise<{ items: unknown[] }>;
  getOperatorList(): Promise<unknown>;
  commonObjs: { get(name: string): unknown };
}): Promise<TextContentItem[]> {
  const items = (await page.getTextContent()).items as TextContentItem[];
  if (!mayHaveMathFonts(items)) return items;
  try {
    await page.getOperatorList();
  } catch {
    return items;
  }
  return withMathFontGlyphs(items, (fontName) => {
    try {
      const font = page.commonObjs.get(fontName) as { name?: string } | null;
      return font?.name ?? null;
    } catch {
      return null;
    }
  });
}
