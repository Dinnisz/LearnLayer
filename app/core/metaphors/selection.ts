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
import { aside, cues, foldedForCues, without } from "./cues";
import { fold, requested, terms } from "./intent";
const index = new Map<string, Set<string>>();
for (const ids of concepts.values())
  for (const id of ids) {
    const { triggers } = MetaphorCatalog.byId(id)!;
    for (const word of [...triggers.pt, ...triggers.en]) {
      const term = terms(word).join(" "),
        matches = index.get(term) ?? new Set<string>();
      matches.add(id);
      index.set(term, matches);
    }
  }
const longest = Math.max(1, ...Array.from(index.keys(), (s) => s.split(" ").length));
/** Topics an exercise shows in its formulas and does not name: «5x − 4 = 2x + 11», «f(g(3))», «1/3 + 1/9 + …». */
const shapes: readonly (readonly [id: string, shape: RegExp])[] = [
  // A coefficient or a term beside the unknown: «x = 0» alone is a condition, not an equation to solve.
  [
    "balance-scale",
    /(?<![\p{L}\d^/,.])(?:\d+x(?:\s*[+\-−]\s*\d+)?|x\s*[+\-−]\s*\d+)\s*=\s*[-−]?(?:\d*x(?:\s*[+\-−]\s*\d+)?|\d+)(?![\p{L}\d²³^/])/u,
  ],
  ["function-machine", /\b[fgh]\s*\(\s*[fgh]\s*\(|[fgh]\s*[∘◦]\s*[fgh]/],
  ["half-cake-series", /\d\/\d+\s*\+\s*\d\/\d+\s*\+(?:[^=]*)(?:…|\.\.\.)/],
];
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
    { question, work, area: routed, subject, doubt, emphasis }: Selection,
    allowed: (id: string) => boolean = () => true,
  ): MetaphorCandidate[] {
    const asked = requested(doubt);
    // The router files philosophy and economics with the reading subjects; their logic and market questions are not.
    const named = fold(subject ?? "");
    const area = /econom/.test(named) ? "economics" : /filosof|philos|logic/.test(named) ? "logic" : routed;
    const reading = area === "reading" || /portugues|historia|ingles|lingua|english|history/.test(fold(subject ?? ""));
    if (!asked && (reading || emphasis === "less")) return [];
    const text = without(fold([question, work, doubt].join(" ")));
    // What the student was asked, or asks, says more about the topic than a word of the written solution.
    const matches = new Map<string, Map<string, number>>();
    for (const [source, weight] of [
      [question + " " + (doubt ?? ""), 10],
      [work ?? "", 4],
    ] as const) {
      const tokens = terms(without(fold(source)));
      for (let i = 0; i < tokens.length; i++)
        for (let n = 1; n <= longest && i + n <= tokens.length; n++) {
          const phrase = tokens.slice(i, i + n).join(" ");
          for (const id of index.get(phrase) ?? []) {
            const hits = matches.get(id) ?? new Map<string, number>();
            // A phrase says more than one word of it.
            hits.set(phrase, Math.max(hits.get(phrase) ?? 0, weight + (n - 1) * 3));
            matches.set(id, hits);
          }
        }
    }
    for (const [id, shape] of shapes)
      if (!matches.has(id) && shape.test(question) && !(id === "balance-scale" && /x\s*(?:[²³]|\^)/.test(question)))
        matches.set(id, new Map([["shape", 10]]));
    // The exam's own wording counts as one trigger, and only for a scene its triggers missed.
    for (const id of cues(question, foldedForCues(question)))
      if (!matches.has(id)) matches.set(id, new Map([["cue", 10]]));
    const has = (word: string) => (" " + text + " ").includes(" " + fold(word) + " ");
    const asks = " " + aside(fold(question + " " + (doubt ?? ""))) + " ";
    const excluded = (word: string) => asks.includes(" " + fold(word) + " ");
    const choices = Array.from(matches).flatMap(([id, hits]) => {
      const s = MetaphorCatalog.byId(id)!;
      if (!allowed(id)) return [];
      if (
        (reading && !s.areas.includes("reading")) ||
        (!reading && area && area !== "other" && !s.areas.includes(area))
      )
        return [];
      if (id === "restaurant-queue" && hits.size === 1 && hits.has("cliente") && !has("fila")) return [];
      if ([...s.antiTriggers.pt, ...s.antiTriggers.en].some(excluded)) return [];
      const numeric = /\d/.test(text);
      const bonus =
        numeric && Object.values(s.params).some((p) => p.unit && has(p.unit) && p.symbols.some(has)) ? 3 : 0;
      return [
        {
          id,
          tier: s.tier,
          score:
            [...hits.values()].reduce((a, b) => a + b, 0) +
            bonus +
            (numeric && s.tier === "Q" ? 2 : 0) +
            (asked ? 1 : 0),
        },
      ];
    });
    // An illustrative scene gives way to one that shows the exercise's own numbers or structure, unless it fits better.
    const strong = Math.max(0, ...choices.filter((c) => c.tier !== "I").map((c) => c.score));
    let remaining = 4500;
    return choices
      .filter((c) => c.tier !== "I" || c.score > strong)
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
