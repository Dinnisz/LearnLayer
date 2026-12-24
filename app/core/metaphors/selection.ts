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
/** Triggers that need their small words: «em série» without them is «série», and a series of powers is no circuit. */
const whole: [phrase: string, id: string][] = [];
for (const ids of concepts.values())
  for (const id of ids) {
    const { triggers } = MetaphorCatalog.byId(id)!;
    for (const word of [...triggers.pt, ...triggers.en]) {
      const words = terms(word),
        term = words.join(" "),
        matches = index.get(term) ?? new Set<string>();
      // Letters alone («f∘g», «Ω») are any two letters of a formula once folded: `shapes` reads those.
      if (words.every((w) => w.length === 1)) continue;
      if (words.length === 1 && fold(word).includes(" ")) {
        whole.push([fold(word), id]);
        continue;
      }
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
  ["function-machine", /\b[fgh]\s*\(\s*[fgh]\s*\(|\b[fgh]\s*(?:[∘◦]|\\circ)\s*[fgh]\b|\b[fgh] o [fgh]\b/],
  ["water-circuit", /\d\s*[kM]?[Ω\u2126]/u],
  ["sun-shadow-projection", /(?<!\p{L})[uvw]\u20d7?\s*[·⋅]\s*[uvw](?!\p{L})/u],
  ["light-switches-logic", /(?<!\p{L})[pqr]\s*[∧∨]\s*[~¬]?\s*[pqr](?!\p{L})/iu],
  // An exponent with i: «2e^{iπ/3}», «e^(−5πi/6)».
  ["turntable-zoom-complex", /e\s*\^\s*[({]*\s*[-−]?\s*(?:i(?![\p{L}]*[a-z])|\d*\s*π\s*i)/u],
  ["half-cake-series", /\d\/\d+\s*\+\s*\d\/\d+\s*\+(?:[^=]*)(?:…|\.\.\.)/],
];
/** What a scene must never be offered for, whatever word matched it: read on the question and the solution's headings. */
const vetoes: Record<string, (raw: string, folded: string) => boolean> = {
  // «Resolve a equação» of a square, a sine or a logarithm: the balance only undoes sums and products.
  "balance-scale": (raw, folded) =>
    /\b(?:2 a|segunda|second) (?:ordem|order)\b|\b(?:diferencia(?:l|is)|differential)\b/.test(folded) ||
    /x\s*(?:[²³]|\^)|√|\|\s*x|(?<!\p{L})(?:sen|sin|cos|tan|tg|log|ln)(?!\p{L})|\^\s*[({]*[-−]?\d*x|y['′]/u.test(raw),
  // `double` is a type, and «doubles» its plural.
  "doubling-jar": (_, folded) => /\b(?:java|string|int|float|println|compila\w*|compiler?)\b/.test(folded),
  "bucket-rate": (_, folded) => /\bph\b|\bneutraliz\w+|\btitula\w+|\btitration\b/.test(folded),
  // The circle gives a sine its value; it does not differentiate it.
  "bike-wheel-valve": (_, folded) =>
    /\b(?:derivadas?|derivatives?|primitivas?|integra(?:l|is)|integrals?)\b/.test(folded),
  "rubber-grid": (_, folded) => /\bexponenci(?:al|ais) (?:de |da )?matri\w+|\bmatrix exponentials?\b/.test(folded),
};
/** The solution's own headings: what it is about. A word in one of its notes is only passing by. */
export const headings = (work: string): string | null => {
  const lines = work.split("\n").filter((line) => /^(?:Subject|Topic|Asks|Step \d+):/.test(line));
  return lines.some((line) => !line.startsWith("Subject:"))
    ? lines.map((l) => l.replace(/^[^:]*:/, "")).join("\n")
    : null;
};
/** Past this length a question carries its whole group, whose text is about more than the item asked. */
const groupLength = 400;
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
    const titles = headings(work ?? "");
    const topical = new Set<string>(),
      mentioned = new Set<string>();
    for (const [source, weight, evidence] of [
      [question, 10, [topical]],
      [doubt ?? "", 10, [topical, mentioned]],
      [titles ?? "", 11, [topical, mentioned]],
      [work ?? "", 4, [mentioned]],
    ] as const) {
      const hit = (id: string, phrase: string, points: number) => {
        const hits = matches.get(id) ?? new Map<string, number>();
        hits.set(phrase, Math.max(hits.get(phrase) ?? 0, points));
        matches.set(id, hits);
        for (const set of evidence) set.add(id);
      };
      const folded = without(fold(source));
      for (const [phrase, id] of whole) if (` ${folded} `.includes(` ${phrase} `)) hit(id, phrase, weight);
      const tokens = terms(folded);
      for (let i = 0; i < tokens.length; i++)
        for (let n = 1; n <= longest && i + n <= tokens.length; n++) {
          const phrase = tokens.slice(i, i + n).join(" ");
          // A phrase says more than one word of it.
          for (const id of index.get(phrase) ?? []) hit(id, phrase, weight + (n - 1) * 3);
        }
    }
    // A scene only a note of the solution names is about something else: «the speed doubles», «no air resistance».
    if (titles !== null) for (const id of matches.keys()) if (!topical.has(id)) matches.delete(id);
    // And one the solution never names belongs to another item of a long group.
    if (titles !== null && question.length > groupLength)
      for (const id of matches.keys()) if (!mentioned.has(id)) matches.delete(id);
    for (const [id, shape] of shapes)
      if (!matches.has(id) && shape.test(question) && !(id === "balance-scale" && /x\s*(?:[²³]|\^)/.test(question)))
        matches.set(id, new Map([["shape", 10]]));
    // The exam's own wording counts as one trigger, and only for a scene its triggers missed.
    for (const id of cues(question, foldedForCues(question)))
      if (!matches.has(id)) matches.set(id, new Map([["cue", 10]]));
    const has = (word: string) => (" " + text + " ").includes(" " + fold(word) + " ");
    const asks = " " + aside(fold(question + " " + (doubt ?? ""))) + " ";
    const excluded = (word: string) => asks.includes(" " + fold(word) + " ");
    const about = question + "\n" + (titles ?? "");
    const foldedAbout = fold(about);
    const choices = Array.from(matches).flatMap(([id, hits]) => {
      const s = MetaphorCatalog.byId(id)!;
      if (!allowed(id)) return [];
      if (
        (reading && !s.areas.includes("reading")) ||
        (!reading && area && area !== "other" && !s.areas.includes(area))
      )
        return [];
      if (vetoes[id]?.(about, foldedAbout)) return [];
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
