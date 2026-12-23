// What the mascot is saying about the figure, word by word: the sentence under the figure, the words in it that name a
// piece of the analogy (or the exercise's letter for it), and the short hold the action makes as that word is said.
import type { MetaphorSpec } from "./types";
export interface Said {
  text: string;
  /** Where the sentence starts in the whole line. */
  start: number;
}
export interface Mention {
  key: string;
  from: number;
  to: number;
}
/** The words a sentence may use for a piece: what it is («Saco») and what it stands for («Incógnita»). */
export function namesOf(spec: MetaphorSpec, part: string | null | undefined, t: (key: string) => string) {
  const labelKey = spec.parts.find((p) => p.id === part)?.labelKey;
  if (!part || !labelKey) return [];
  const concept = spec.mapping.find((m) => m.thingKey === labelKey)?.conceptKey;
  return [{ key: part, label: t(labelKey) }, ...(concept ? [{ key: part, label: t(concept), whole: true }] : [])];
}
const plain = (s: string) => s.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase();
/** The sentence being said when `progress` (0–1) of `say` has been spoken. */
export function sentenceAt(say: string, progress: number): Said {
  const at = Math.max(0, Math.min(say.length - 1, Math.floor(progress * say.length)));
  const pattern = /[^.!?…]+[.!?…]*\s*/g;
  let match: RegExpExecArray | null;
  while ((match = pattern.exec(say)))
    if (at < match.index + match[0].length) return { text: match[0].trim(), start: match.index };
  return { text: say.trim(), start: 0 };
}
/**
 * The places in `text` where a piece is named: its label as written («balão maior»), or failing that one of its words
 * with the ending changed («balões» for «balão»), accents and case ignored; and the exercise's letters, as words, with
 * their case («x», «R»).
 */
export function mentions(
  text: string,
  names: readonly { key: string; label: string; whole?: boolean }[],
  letters: readonly { key: string; symbol: string }[] = [],
): Mention[] {
  const found: Mention[] = [];
  const flat = plain(text);
  for (const { key, label, whole: strict } of names) {
    const whole = plain(label).trim();
    if (!whole) continue;
    // Whole words: «nó» is not in «novo», and the plural «fatias» is marked to its end.
    const exact = new RegExp(
      "(^|[^\\p{L}])(" + whole.replace(/[.*+?^${}()|[\]\\]/g, "\\$&") + "(?:e?s)?)(?!\\p{L})",
      "u",
    ).exec(flat);
    // In a word this short the accent is the difference: «nó» is a piece, «no» is not.
    const said =
      exact && text.slice(exact.index + exact[1]!.length, exact.index + exact[1]!.length + label.trim().length);
    if (exact && (whole.length > 3 || said!.toLowerCase() === label.trim().toLowerCase())) {
      const from = exact.index + exact[1]!.length;
      found.push({ key, from, to: from + exact[2]!.length });
      continue;
    }
    // A concept is matched whole («caso base», «premissas»), never by one of its words: «entram» is not «Entrada».
    if (strict) {
      const forms = whole.split(/\s+/).map((w) => w.slice(0, w.length > 4 ? -1 : undefined) + "\\p{L}{0,2}");
      const m = new RegExp("(^|[^\\p{L}])(" + forms.join("\\s+") + ")(?!\\p{L})", "u").exec(flat);
      if (m) found.push({ key, from: m.index + m[1].length, to: m.index + m[0].length });
      continue;
    }
    for (const word of whole.split(/\s+/).filter((w) => w.length >= 4)) {
      const stem = word.slice(0, Math.max(3, word.length - 2));
      const m = new RegExp("(^|[^\\p{L}])(" + stem + "\\p{L}*)", "u").exec(flat);
      if (m) {
        const i = m.index + m[1].length;
        found.push({ key, from: i, to: i + m[2].length });
        break;
      }
    }
  }
  for (const { key, symbol } of letters) {
    // «a», «e» and «o» are Portuguese words long before they are symbols.
    if (/^[aeo]$/i.test(symbol)) continue;
    const escaped = symbol.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
    const m = new RegExp("(^|[^\\p{L}\\p{N}])(" + escaped + ")(?![\\p{L}\\p{N}])", "u").exec(text);
    if (m) found.push({ key, from: m.index + m[1].length, to: m.index + m[1].length + symbol.length });
  }
  return found.sort((a, b) => a.from - b.from).filter((m, i, all) => i === 0 || m.from >= all[i - 1].to);
}
/**
 * The action's progress with a hold: it stops at `at` (a phase boundary) for `length` of the beat while the key word
 * is said, and makes up the time after, so it still starts at 0 and settles at 1 when it did. Pure in `u`.
 */
export function held(u: number, at: number, length: number) {
  if (length <= 0 || at <= 0 || at >= 1 || at + length >= 1) return u;
  if (u <= at) return u;
  if (u <= at + length) return at;
  return at + ((u - at - length) * (1 - at)) / (1 - at - length);
}
/** The phase boundary nearest to `u` inside the action, where a hold reads as a pause rather than a stall. */
export function holdPoint(u: number, phases: readonly number[] = [0, 0.33, 0.67, 1]) {
  const inner = phases.filter((p) => p >= 0.15 && p <= 0.85);
  if (!inner.length) return 0.5;
  return inner.reduce((best, p) => (Math.abs(p - u) < Math.abs(best - u) ? p : best));
}
