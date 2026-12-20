import { punnettSquare } from "../illustrations/animated/chemistry";
import type { MetaphorState } from "./types";
// Short, symbolic classroom exercises. No external sequence services or experimental inputs.
export function classroom(
  id: string,
  state: MetaphorState,
  items: string[],
  question: string,
  work: string,
): boolean | null {
  if (id === "card-decks-meiosis") {
    if (items.length !== 2 || items.some((x) => x.length !== 2)) return false;
    const cells = punnettSquare(items[0], items[1])?.cells.flat();
    if (!cells || !cells.every((x) => work.includes(x))) return false;
    state.items = items;
    state.ops = cells;
    return true;
  }
  if (id === "newspaper-pile-strata") {
    if (items.length < 2 || items.length > 7 || !items.every((x) => question.includes(x))) return false;
    const order = work.split(/[\s,→<]+/).filter((s) => items.includes(s));
    if (items.join(",") !== order.join(",")) return false;
    state.items = items;
    return true;
  }
  if (id === "zipper-dna") {
    const strand = items.join("").toUpperCase();
    if (!/^[ACGT]{2,8}$/.test(strand) || !question.includes(strand)) return false;
    const complement = Array.from(strand, (b) => "TGCA"["ACGT".indexOf(b)]);
    if (!work.includes(complement.join(""))) return false;
    state.items = Array.from(strand);
    state.ops = complement;
    return true;
  }
  if (id === "recipe-photocopy-protein") {
    const code = "FFLLSSSSYY**CC*WLLLLPPPPHHQQRRRRIIIMTTTTNNKKSSRRVVVVAAAADDEEGGGG";
    if (
      !items.length ||
      items.length > 6 ||
      !items.every((x) => /^[UCAG]{3}$/.test(x)) ||
      !question.replace(/\s/g, "").includes(items.join(""))
    )
      return false;
    const chain = items.map((x) => code[Array.from(x).reduce((n, b) => n * 4 + "UCAG".indexOf(b), 0)]);
    const stop = chain.indexOf("*");
    if (stop >= 0) chain.splice(stop);
    if (!chain.length || !work.split(/[^A-Z]+/).includes(chain.join(""))) return false;
    state.items = chain;
    return true;
  }
  if (id === "drumbeat-meter") {
    const count = Number(work.match(/(\d+)\s*(?:sílabas|syllables)/i)?.[1]);
    if (!Number.isInteger(count) || count < 1 || count > 16) return false;
    state.values = { n: count, beats: count };
    return true;
  }
  return null;
}
