import { MetaphorCatalog } from "./catalog";
import { candidateBlock } from "./metaphorPrompt";
import { concepts } from "./concepts";
import { integrated } from "./integrated";
import { scored } from "./score";
import type { Emphasis } from "../memory/memory";
export type MetaphorCandidate = { id: string; version: number };
export type Selection = {
  question: string;
  work?: string | null;
  area?: string;
  subject?: string | null;
  doubt?: string | null;
  emphasis?: Emphasis;
};
import { fold, requested } from "./intent";
import { cues, foldedForCues, without } from "./cues";
const index = new Map<string, Set<string>>();
for (const ids of concepts.values())
  for (const id of ids) {
    const { triggers } = MetaphorCatalog.byId(id)!;
    for (const word of [...triggers.pt, ...triggers.en]) {
      const term = fold(word),
        matches = index.get(term) ?? new Set<string>();
      matches.add(id);
      index.set(term, matches);
    }
  }
const longest = Math.max(1, ...Array.from(index.keys(), (s) => s.split(" ").length));
export const MetaphorSelector = {
  /** The scenes a lesson offers the model: only integrated ones (integrated.ts). */
  candidates(selection: Selection): MetaphorCandidate[] {
    return MetaphorSelector.rank(selection, (id) => integrated.has(id));
  },
  /** As candidates, over every scored scene, launched or not: for the reference lessons and their demo. */
  scored(selection: Selection): MetaphorCandidate[] {
    return MetaphorSelector.rank(selection, (id) => scored.includes(id));
  },
  /** The best-matching scenes of the whole catalogue, integrated or not, among those `allowed` keeps. */
  rank(
    { question, work, area, subject, doubt, emphasis }: Selection,
    allowed: (id: string) => boolean = () => true,
  ): MetaphorCandidate[] {
    const asked = requested(doubt);
    const reading = area === "reading" || /portugues|historia|ingles|lingua|english|history/.test(fold(subject ?? ""));
    // An argument's form is what a philosophy question asks about: its scenes are offered as in any other subject.
    const philosophy = /filosofia|philosophy|logica/.test(fold(subject ?? ""));
    if (!asked && ((reading && !philosophy) || emphasis === "less")) return [];
    const text = without(fold([question, work, doubt].join(" "))),
      tokens = text.split(" ");
    const matches = new Map<string, Set<string>>();
    for (let i = 0; i < tokens.length; i++)
      for (let n = 1; n <= longest && i + n <= tokens.length; n++) {
        const phrase = tokens.slice(i, i + n).join(" ");
        for (const id of index.get(phrase) ?? []) {
          const hits = matches.get(id) ?? new Set<string>();
          hits.add(phrase);
          matches.set(id, hits);
        }
      }
    // The exam's own wording counts as one trigger, and only for a scene its triggers missed.
    for (const id of cues(question, foldedForCues(question))) if (!matches.has(id)) matches.set(id, new Set(["cue"]));
    const has = (word: string) => (" " + text + " ").includes(" " + fold(word) + " ");
    const choices = Array.from(matches).flatMap(([id, terms]) => {
      const s = MetaphorCatalog.byId(id)!;
      if (!allowed(id)) return [];
      if (
        (reading && !s.areas.includes("reading") && !(philosophy && s.areas.includes("logic"))) ||
        (!reading && area && area !== "other" && !s.areas.includes(area))
      )
        return [];
      if (id === "restaurant-queue" && terms.size === 1 && terms.has("clientes") && !has("fila")) return [];
      if ([...s.antiTriggers.pt, ...s.antiTriggers.en].some(has)) return [];
      const numeric = /\d/.test(text);
      const bonus =
        numeric && Object.values(s.params).some((p) => p.unit && has(p.unit) && p.symbols.some(has)) ? 3 : 0;
      return [
        { id, tier: s.tier, score: terms.size * 10 + bonus + (numeric && s.tier === "Q" ? 2 : 0) + (asked ? 1 : 0) },
      ];
    });
    const strong = choices.some((c) => c.tier !== "I");
    let remaining = 4200;
    return choices
      .filter((c) => !strong || c.tier !== "I")
      .sort((a, b) => b.score - a.score || a.id.localeCompare(b.id))
      .filter((c) => {
        const size = candidateBlock(c.id).length;
        if (size > remaining) return false;
        remaining -= size;
        return true;
      })
      .slice(0, emphasis === "more" ? 3 : 2)
      .map(({ id }) => ({ id, version: MetaphorCatalog.version }));
  },
};
