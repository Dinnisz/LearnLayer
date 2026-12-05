// The part of a step's line a lesson's beat talks about («2x», «raio», «f'(x) = 0»), lit in blue inside the line
// while the beat is said (prompt v15's "term"). It is found in the line as drawn, letter for letter (spaces aside),
// and lit with the CSS Custom Highlight API, so the line's words and its typeset formula are never rebuilt; a term
// that is not in the line lights nothing (CLAUDE.md: a quote that is not in the text is never marked).

import { typeset } from "../components/Math";

/** The text of `term` as it is drawn: as written, and typeset when it is a piece of formula («\frac{1}{2}» → «12»). */
export function drawnForms(term: string): string[] {
  const forms = new Set<string>();
  const plain = term.replace(/\$/g, "").trim();
  if (plain !== "") forms.add(plain);
  const html = plain === "" ? null : typeset(plain);
  if (html) {
    const holder = document.createElement("span");
    holder.innerHTML = html;
    // KaTeX's own copy for screen readers is not drawn: only the visible glyphs count.
    holder.querySelectorAll(".katex-mathml").forEach((node) => node.remove());
    const drawn = (holder.textContent ?? "").trim();
    if (drawn !== "") forms.add(drawn);
  }
  return [...forms];
}

const squeeze = (text: string) => text.replace(/\s+/gu, "").replace(/[′’]/gu, "'").replace(/−/gu, "-");

/**
 * The range of `root`'s drawn text that reads `needle` (spaces aside), or null when it is not there. A needle of
 * fewer than two letters is too easy to find anywhere and lights nothing.
 */
export function findDrawn(root: Node, needle: string): Range | null {
  const wanted = squeeze(needle);
  if (Array.from(wanted).length < 2) return null;
  const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT, {
    acceptNode: (node) =>
      node.parentElement?.closest(".katex-mathml, .stage-pitfall")
        ? NodeFilter.FILTER_REJECT
        : NodeFilter.FILTER_ACCEPT,
  });
  // Every drawn character but spaces, with the text node and offset it is at.
  const chars: { node: Text; offset: number }[] = [];
  let joined = "";
  for (let node = walker.nextNode(); node; node = walker.nextNode()) {
    const text = node as Text;
    const value = text.data;
    for (let index = 0; index < value.length; index += 1) {
      const piece = squeeze(value[index]!);
      if (piece === "") continue;
      joined += piece;
      chars.push({ node: text, offset: index });
    }
  }
  const at = joined.indexOf(wanted);
  if (at < 0) return null;
  const first = chars[at]!;
  const last = chars[at + wanted.length - 1]!;
  const range = document.createRange();
  range.setStart(first.node, first.offset);
  range.setEnd(last.node, last.offset + 1);
  return range;
}

const highlightName = "lesson-term";

/** Lights `term` in `root` (the step's card); returns whether it was found. Clears whatever was lit before. */
export function lightTerm(root: Element | null, term: string | null): boolean {
  const registry = (globalThis as { CSS?: { highlights?: Map<string, unknown> } }).CSS?.highlights;
  const Highlighter = (globalThis as { Highlight?: new (...ranges: Range[]) => unknown }).Highlight;
  if (!registry || !Highlighter) return false;
  registry.delete(highlightName);
  if (!root || !term) return false;
  for (const form of drawnForms(term)) {
    const range = findDrawn(root, form);
    if (range) {
      registry.set(highlightName, new Highlighter(range));
      return true;
    }
  }
  return false;
}
