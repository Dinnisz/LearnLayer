import type { LessonRequest } from "../lesson/mascotLessonProvider";
import { requested } from "./intent";
import { guide } from "./guides";
import { meanings } from "./meanings";
import { score } from "./score";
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
    "- " + id + " " + level,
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
    "holds " + s.holds,
    "never " + s.neverFor,
    "breaks " + s.breaks.map((b) => b.id + "=" + b.text).join(" / "),
  ].join("\n");
}
export function catalogMessage(r: Pick<LessonRequest, "doubt" | "metaphors" | "analogyEmphasis">) {
  const pref = requested(r.doubt)
    ? "An analogy was requested: pick the catalog entry that holds for this question and stage its five shots."
    : r.analogyEmphasis === "less"
      ? "Student prefers fewer analogies."
      : r.analogyEmphasis === "more"
        ? "Student likes analogies."
        : "";
  const blocks = r.metaphors?.map((c) => candidateBlock(c.id)).filter(Boolean) ?? [];
  return (
    (pref ? "\n" + pref : "") +
    (blocks.length ? "\nANALOGY CATALOG (pick at most one or none):\n" + blocks.join("\n") : "")
  );
}
