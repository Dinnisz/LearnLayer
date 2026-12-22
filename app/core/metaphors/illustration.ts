// The picture without the numbers. When the app cannot confirm an exercise's values against the scene's relation (a unit
// it does not read, a law it does not draw, a statement worded its own way), the scene can still carry the idea, as long
// as what it shows is true of this exercise: two resistors in parallel, a source that approaches, a step-down
// transformer. Nothing numeric is written on it. A value that contradicts the solution is never an illustration.
import { formulaText } from "./evidence";
import { fold } from "./intent";
import { plain } from "./binding";
import { initial, type Values } from "./spec";
import type { MetaphorSpec, MetaphorState } from "./types";

interface Exercise {
  /** The statement and the solution, folded: lower case, no accents, no symbols. */
  text: string;
  question: string;
  work: string;
  variant: string;
  /** The values the app did confirm. */
  v: Values;
}
type Drawn = { variant?: string; values?: Values } | null;

const one = (yes: RegExp, no: RegExp, text: string) => yes.test(text) && !no.test(text);
const between = (n: number | undefined, low: number, high: number) =>
  n !== undefined && Number.isInteger(n) && n >= low && n <= high ? n : undefined;

/** Turns of each side of a transformer, however the statement orders them. */
export function turns(question: string): [number, number] | null {
  const text = formulaText(question);
  const side = (name: string) => {
    const found =
      new RegExp("(\\d+)\\s*(?:espiras|turns)?\\s*(?:no|do|in the|on the)\\s+(?:enrolamento\\s+)?" + name, "i").exec(
        text,
      ) ?? new RegExp(name + "[^.;,\\d]{0,40}?(\\d+)\\s*(?:espiras|turns)", "i").exec(text);
    return found ? Number(found[1]) : NaN;
  };
  const pair: [number, number] = [side("prim[aá]r(?:io|y)"), side("(?:second[aá]ry|secund[aá]rio)")];
  return pair.every((n) => n > 0) ? pair : null;
}

/** «Todos os M são P. Todos os S são M. Logo, todos os S são P.», in either order of the premises. */
export function isBarbara(question: string): boolean {
  const statements = Array.from(
    fold(question.replace(/[.,;:\n]+/g, " | ")).matchAll(
      /(?:todos|todas|all) (?:os |as |the )?(.+?) (?:sao|are) (.+?)(?= (?:todos|todas|all|logo|portanto|therefore|o|e|the|is)\b|$)/g,
    ),
    (m) => [m[1]!, m[2]!] as const,
  );
  if (statements.length !== 3) return false;
  const [a, b, end] = statements as [readonly [string, string], readonly [string, string], readonly [string, string]];
  const chained = (first: readonly [string, string], second: readonly [string, string]) =>
    first[1] === second[0] && end[0] === first[0] && end[1] === second[1];
  return chained(a, b) || chained(b, a);
}

/** How many balls the bag holds: the total said, or the colours added up. */
function balls(question: string): number | undefined {
  const text = fold(question);
  const colours = Array.from(
    text.matchAll(
      /(\d+) (?:bolas |sao |balls |are )?(?:azu|verde|branc|pret|vermelh|amarel|blue|green|white|black|red|yellow)/g,
    ),
    (m) => Number(m[1]),
  );
  const said = Array.from(text.matchAll(/(\d+) (?:bolas|balls|cartas|cards|fichas)/g), (m) => Number(m[1]));
  const sum = colours.length > 1 ? colours.reduce((a, b) => a + b, 0) : 0;
  const total = Math.max(sum, ...said, 0);
  return total > 1 ? total : undefined;
}

const quadrants = [
  [/\b(primeiro|1|first) quadrant/, 53],
  [/\b(segundo|2|second) quadrant/, 127],
  [/\b(terceiro|3|third) quadrant/, 233],
  [/\b(quarto|4|fourth) quadrant/, 307],
] as const;

const rules: Record<string, (x: Exercise) => Drawn> = {
  "bucket-rate": ({ text, variant, v }) => {
    if (variant === "exponential")
      return one(/descarreg|discharg/, /inicialmente descarregad|initially (un|dis)charged/, text) ? null : {};
    if (v.inflow !== undefined && v.outflow !== undefined && v.inflow <= v.outflow) return null;
    return /esvazia|diminui|decresc|baixa|\bempt(y|ies)|decreas/.test(text) ? null : {};
  },
  "water-circuit": ({ text, question, variant }) => {
    const parallel = /paralel|parallel/.test(text),
      series = /\bserie\b|\bseries\b/.test(text);
    const named = Math.max(0, ...Array.from(formulaText(question).matchAll(/\bR([1-9])\b/g), (m) => Number(m[1])));
    if (named > 3) return null;
    // Both words on the page: the statement alone does not say which part is meant, the model's reading does.
    if (parallel && series) return { variant };
    if (!parallel && !series) return named > 1 && variant === "single" ? null : { variant };
    return { variant: (parallel ? "parallel" : "series") + (named === 3 ? 3 : 2) };
  },
  "two-balls-drop": ({ text }) =>
    one(/horizontal|largad|queda|dropped/, /obliqu|inclinad|angulo|angle/, text) ? {} : null,
  "duck-doppler": ({ text, variant }) => {
    const nearer = /aproxim|approach|toward/.test(text),
      farther = /afast|away|reced/.test(text);
    if (nearer === farther) return nearer ? { variant } : null;
    return { variant: nearer ? "towards" : "away" };
  },
  "spring-mass": () => ({}),
  "gears-transformer": ({ text, question }) => {
    // The turns when they are given, else the voltages in the order they are said.
    const coil = (name: string) =>
      Number(new RegExp(name + "\\s*=\\s*(\\d+(?:\\.\\d+)?)").exec(plain(question))?.[1] ?? NaN);
    const said = turns(question) ?? ([coil("Np"), coil("Ns")] as const);
    const volts = Array.from(plain(question).matchAll(/(\d+(?:\.\d+)?)\s*V(?![\p{L}\d])/gu), (m) => Number(m[1]));
    const pair = said.every((n) => n > 0) ? said : volts.length > 1 ? ([volts[0]!, volts[1]!] as const) : null;
    const down = pair ? pair[1] < pair[0] : /abaixador|redutor|baixar|step down/.test(text);
    const up = pair ? pair[1] > pair[0] : /elevador|step up/.test(text);
    if (up === down) return null;
    return { values: up ? { Np: 50, Ns: 100 } : { Np: 100, Ns: 50 } };
  },
  "speedometer-odometer": ({ text }) =>
    /velocidade|speed|velocity/.test(text) && !/desaceler|trava|inverte|negativa|brak|decelerat/.test(text) ? {} : null,
  "doubling-jar": ({ text }) => (/metade|decresc|decai|half|halv|decay/.test(text) ? null : {}),
  "stairs-slope": ({ text, work, v }) => {
    if (v.dx !== undefined && v.dy !== undefined && v.dy * v.dx <= 0) return null;
    return /decrescente|negativ|decreas/.test(text) || /=\s*[-−]\s*\d[^=]*$/.test(work.trim()) ? null : {};
  },
  "dominoes-induction": () => ({}),
  "russian-dolls-recursion": ({ question }) => {
    const call = /(?:\b(?:fat\w*|fact\w*|f)\s*\(\s*(\d+)\s*\)|\b(\d+)\s*!)/i.exec(formulaText(question));
    if (!call) return {};
    const n = between(Number(call[1] ?? call[2]), 1, 6);
    return n ? { values: { n } } : null;
  },
  "nested-boxes-classes": ({ question }) => (isBarbara(question) ? {} : null),
  "particle-box-gas": () => ({}),
  "mountain-pass-activation": ({ text, work, question }) => {
    const signs = Array.from(
      formulaText(question + "\n" + work).matchAll(/ΔH\w*\s*[=≈]\s*([-+]?)\s*\d/g),
      (m) => m[1] === "-",
    );
    const out = /exotermic|exothermic/.test(text) || signs.includes(true),
      taken = /endotermic|endothermic/.test(text) || signs.includes(false);
    return out && taken ? null : { values: { Ea: 60, delta: taken ? 15 : -15 } };
  },
  "trophic-relay-energy": ({ v }) => (v.efficiency !== undefined ? { values: { efficiency: v.efficiency } } : {}),
  "bike-wheel-valve": ({ text, v }) => {
    if (v.angle !== undefined) return { values: { angle: v.angle } };
    const found = quadrants.filter(([name]) => name.test(text));
    return found.length > 1 ? null : { values: { angle: found[0]?.[1] ?? 53 } };
  },
  "newspaper-pile-strata": ({ text }) =>
    /\b(invertid|inversao|dobra|falha|intrus|discordan|overturn|fold|fault)/.test(
      text.replace(
        /\b(sem|nao|without|not|no) (houve |ha )?(\w+ )?(invertid\w*|inversao|overturned|folds?|faults?|falhas?|dobras?)/g,
        "",
      ),
    )
      ? null
      : {},
  "full-bus-saturation": ({ text }) =>
    /por dissolver|excesso|deposit|precipit|nao se dissolve|undissolved|excess/.test(text) ? {} : null,
  "galton-board": ({ v, question }) => {
    const said = /(\d+)\s*(?:vezes|times|lan[cç]amentos|tosses|provas|trials)/i.exec(formulaText(question));
    const n = between(v.n ?? (said ? Number(said[1]) : undefined), 3, 8);
    if (!n) return null;
    // «exatamente 5 caras» in 8 throws: the column of 5. Not said, the middle one.
    const p = v.p ?? 0.5,
      asked = /(?:exa[ct]*tamente|exactly|sair|obter|get)\D{0,24}(\d+)/i.exec(formulaText(question));
    return { values: { n, p, k: between(v.k ?? (asked ? Number(asked[1]) : undefined), 0, n) ?? Math.round(n * p) } };
  },
  "marble-bag": ({ text, question }) => {
    const total = balls(question);
    if (total === undefined) return null;
    const again = /com reposicao|with replacement/.test(text),
      kept = /sem reposicao|without replacement/.test(text);
    // Past nine balls the bag is simply full: nobody can count them through its side.
    return again && kept
      ? null
      : { variant: again ? "replace" : "remove", values: { total: Math.min(10, total), good: 1 } };
  },
};

/**
 * The scene as a picture of this exercise with no numbers on it: null when it would not be true of it, undefined when
 * the scene has no rule of its own (its example then serves, unless `contradicts` says otherwise).
 */
export function illustration(
  s: MetaphorSpec,
  variant: string,
  v: Values,
  question: string,
  work: string,
): MetaphorState | null | undefined {
  const rule = rules[s.id];
  if (!rule) return undefined;
  const drawn = rule({ text: fold(question + "\n" + work), question, work, variant, v });
  return drawn ? { ...initial(s, drawn.variant ?? variant, drawn.values), idea: true } : null;
}
