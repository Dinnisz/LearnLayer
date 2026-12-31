// The figure a question names on another page, cut out for the stage: Geografia A 2026 1.1 rests on «Figura 1A», a
// page before; the model read it, the student never saw it (Mac report 2026-11-23, B14). An exam prints a chart with
// no text of its own, its caption («Figura 1A – …», sometimes over two lines) under or over it, and its source
// («Fonte: …») right under the caption: the chart is the blank between the caption and the text on its other side.

import { linesOf, type PageText, type Rect } from "../pdf/page";

/** «Figura 1A», «Figuras 1A e 1B», «Documento 2», «Tabela 1»: the names a question gives, as «figura 1a». */
export function namedFigures(question: string): string[] {
  const found: string[] = [];
  const mention =
    /\b(Figuras?|Fig\.|Gr[áa]ficos?|Tabelas?|Quadros?|Documentos?|Doc\.)\s+(\d{1,2}[A-Za-z]?(?:\s*(?:,|e)\s*\d{1,2}[A-Za-z]?)*)/giu;
  for (const match of question.matchAll(mention)) {
    const kind = kindName(match[1]!);
    for (const id of match[2]!.split(/\s*(?:,|e)\s*/u)) found.push(`${kind} ${id.toLowerCase()}`);
  }
  return [...new Set(found)];
}

/** «Figuras», «Fig.», «Gráfico» → «figura», «figura», «grafico». */
function kindName(word: string): string {
  const lower = word.toLowerCase();
  if (lower.startsWith("fig")) return "figura";
  if (lower.startsWith("gr")) return "grafico";
  if (lower.startsWith("tab")) return "tabela";
  if (lower.startsWith("quad")) return "quadro";
  return "documento";
}

type Line = { text: string; bounds: Rect };

const isSource = (text: string) => /^\s*Fonte/iu.test(text);

/** The caption's name, «figura 1a», when `text` starts one. */
function captionName(text: string): string | null {
  const caption = /^\s*(Figura|Gr[áa]fico|Tabela|Quadro|Documento)\s+(\d{1,2}[A-Za-z]?)\b/iu.exec(text);
  return caption ? `${kindName(caption[1]!)} ${caption[2]!.toLowerCase()}` : null;
}

/**
 * The last line of the source that starts at `lines[at]`: a long one goes on over two or three lines (Geografia A 2026,
 * figure 4), in the same small letters and with no gap.
 */
function sourceEnd(lines: Line[], at: number): Line {
  let end = at;
  while (end + 1 < lines.length && end - at < 3) {
    const [line, next] = [lines[end]!, lines[end + 1]!];
    const gap = line.bounds.y - (next.bounds.y + next.bounds.height);
    const height = lines[at]!.bounds.height;
    if (gap > height * 0.6 || next.bounds.height > height * 1.15) break;
    if (isSource(next.text) || captionName(next.text) !== null || /^\s*(?:\*\s*)?\d{1,2}\.(?:\d|\s)/u.test(next.text))
      break;
    end += 1;
  }
  return lines[end]!;
}

/**
 * Where figure `name` («figura 1a») is on `page`, its caption and source with it; null when its caption isn't printed
 * there, or the page's text doesn't show which side of the caption the figure is on.
 */
export function figureOnPage(page: PageText, name: string): Rect | null {
  const lines: Line[] = linesOf(page, 0, page.text.length)
    .filter((line) => line.text.trim() !== "")
    .sort((a, b) => b.bounds.y + b.bounds.height - (a.bounds.y + a.bounds.height));
  const at = lines.findIndex((line) => captionName(line.text) === name);
  if (at < 0) return null;
  const height = lines[at]!.bounds.height;
  // The caption's own lines: those right under it that are no source and no other caption.
  let end = at;
  while (
    end + 1 < lines.length &&
    !isSource(lines[end + 1]!.text) &&
    captionName(lines[end + 1]!.text) === null &&
    lines[end]!.bounds.y - (lines[end + 1]!.bounds.y + lines[end + 1]!.bounds.height) < height * 0.6
  )
    end += 1;
  const below = lines[end + 1];
  const media = page.mediaBox;
  const x = media.x + 40;
  const width = media.width - 80;
  const captionTop = lines[at]!.bounds.y + lines[at]!.bounds.height;
  if (below && isSource(below.text) && lines[end]!.bounds.y - (below.bounds.y + below.bounds.height) < height * 1.5) {
    // Caption under the figure: up to the text over it.
    const above = lines[at - 1];
    if (!above) return null;
    const bottom = sourceEnd(lines, end + 1).bounds.y - 3;
    const top = above.bounds.y - 2;
    return top - captionTop > height * 3 ? { x, y: bottom, width, height: top - bottom } : null;
  }
  // Caption over the figure: down to its source, or to the next text.
  const next = lines.slice(end + 1);
  const source = next.find((line) => isSource(line.text));
  const stop = source ?? next[0];
  if (!stop) return null;
  const bottom = source ? sourceEnd(lines, lines.indexOf(source)).bounds.y - 3 : stop.bounds.y + stop.bounds.height + 2;
  const top = captionTop + 3;
  return top - bottom > height * 4 ? { x, y: bottom, width, height: top - bottom } : null;
}

/**
 * The figures `question` names that are printed on another page (the two before or after its own), each cut out
 * (`figureOnPage`). At most two: what the stage shows beside the question.
 */
export function figuresElsewhere(
  question: { text: string; groupText: string },
  page: PageText,
): { pageIndex: number; region: Rect; name: string }[] {
  // The question's own names; the group's statement only when it names none (it names every figure of the group).
  const own = namedFigures(question.text);
  const names = own.length > 0 ? own : namedFigures(question.groupText);
  if (names.length === 0) return [];
  const found: { pageIndex: number; region: Rect; name: string }[] = [];
  const count = page.pageCount();
  for (const name of names) {
    // Not one printed on the question's own page: its crop holds it.
    if (figureOnPage(page, name)) continue;
    for (const at of [page.index - 1, page.index + 1, page.index - 2, page.index + 2]) {
      if (at < 0 || at >= count) continue;
      const other = page.page(at);
      const region = other ? figureOnPage(other, name) : null;
      if (region) {
        found.push({ pageIndex: at, region, name });
        break;
      }
    }
  }
  return found.slice(0, 2);
}
