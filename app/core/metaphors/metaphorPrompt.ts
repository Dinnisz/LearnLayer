import type { LessonRequest } from "../lesson/mascotLessonProvider";
import { requested } from "./intent";
import { guide } from "./guides";
import { meanings } from "./meanings";
import { score } from "./score";
import { shots } from "./shots";
import { registry } from "./registry";
export function candidateBlock(id: string) {
  const s = registry.byId(id);
  if (!s) return "";
  const maps = s.parts.map((p) => p.id + "=" + p.standsFor).join(",");
  const params =
    s.tier === "I"
      ? ""
      : Object.entries(s.params)
          .map(([k, p]) => k + (p.unit ? "(" + p.unit + ")" : ""))
          .join(",");
  const actions = s.actions
    // A second action says what it shows, so the model can tell «heavier» from «release» without guessing.
    .map(
      (a) =>
        a.id +
        "[" +
        guide(s, a) +
        "]" +
        (s.breaks.some((b) => b.visual === a.id) ? "(limit beat only)" : a.shows !== a.id ? " (" + a.shows + ")" : ""),
    )
    .join(", ");
  const plan = score(id);
  const alternatives = [
    ...new Set(
      s.variants.flatMap((v) => {
        const alt = score(id, v);
        return alt && alt.row !== plan?.row ? [alt.row] : [];
      }),
    ),
  ];
  const level = { Q: "quantitative", I: "illustrative", E: "structural" }[s.tier];
  return [
    "- id: " + id,
    "level " + level,
    "variants " + s.variants.join("|"),
    "parts " + maps,
    ...(meanings[id] ? ["means " + meanings[id]] : []),
    "bind " + params,
    "actions " + actions,
    ...(plan
      ? [
          "Exact score (break then action/part/from/to): " + plan.row,
          ...(id === "energy-stairs" ? ["For absorption: " + score(id, null, true)!.row] : []),
          ...alternatives.map(
            (row) => "Instead for " + s.variants.filter((v) => score(id, v)?.row === row).join("|") + ": " + row,
          ),
        ]
      : []),
    ...(shots[id]
      ? [
          "seen in each shot (N = what this exercise gives there: a value, or which side is larger): " +
            shots[id].map((x, i) => i + 1 + ") " + x).join(" "),
        ]
      : []),
    "holds " + s.holds,
    "never " + s.neverFor,
    "breaks " + s.breaks.map((b) => b.id + "=" + b.text).join(" / "),
  ].join("\n");
}
/** Said last, next to the catalog: without it the model often named an entry and then staged none of its scenes. */
const staging = `
IF "analogy"."id" IS NOT NULL, "beats" MUST CONTAIN FIVE CONSECUTIVE BEATS WITH A "scene", one per shot of that entry's exact score, in order, copying its action, part, from and to with "set": []. Four have kind "analogy" and the limit shot has kind "limit". They come early, right after the opening beat, one short sentence each, and each names the piece its shot points at and the thing of this exercise it stands for. Each sentence must be true of what "seen in each shot" says the student sees at that moment, told with this exercise's things and with numbers only from its page, already worked out there; never describe a movement, a piece or an order that is not there. The other beats keep walking the solution with "scene": null. An id without its five staged beats is an invalid reply.
Numbers the page does not give are no reason to refuse an entry: leave them out of "bindings" and the scene shows the idea alone. "breaks" is the id of the break in the score.`;
export function catalogMessage(r: Pick<LessonRequest, "doubt" | "metaphors" | "analogyEmphasis">) {
  const pref = requested(r.doubt)
    ? 'An analogy was requested: pick the catalog entry that fits, unless its "never for" applies.'
    : r.analogyEmphasis === "less"
      ? "Student prefers fewer analogies."
      : r.analogyEmphasis === "more"
        ? "Student likes analogies."
        : "";
  const blocks = r.metaphors?.map((c) => candidateBlock(c.id)).filter(Boolean) ?? [];
  return (
    (pref ? "\n" + pref : "") +
    (blocks.length ? "\nANALOGY CATALOG (pick at most one or none):\n" + blocks.join("\n") + staging : "")
  );
}
