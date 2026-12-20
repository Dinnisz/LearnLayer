import type { LessonRequest } from "../lesson/mascotLessonProvider";
import { requested } from "./selection";
import { MetaphorCatalog } from "./catalog";
export function candidateBlock(id: string) {
  const s = MetaphorCatalog.byId(id);
  if (!s) return "";
  const maps = s.parts.map((p) => p.id + "=" + p.standsFor).join(",");
  const params =
    s.tier === "I"
      ? ""
      : Object.entries(s.params)
          .map(([k, p]) => k + (p.unit ? "(" + p.unit + ")" : ""))
          .join(",");
  const actions = s.actions
    .map((a) => a.id + (s.breaks.some((b) => b.visual === a.id) ? "(limit beat only)" : ""))
    .join(",");
  const level = { Q: "quantitative", I: "illustrative", E: "structural" }[s.tier];
  return [
    "- " + id + " " + level,
    "variants " + s.variants.join("|"),
    "parts " + maps,
    "bind " + params,
    "actions " + actions,
    "holds " + s.holds,
    "never " + s.neverFor,
    "breaks " + s.breaks.map((b) => b.id + "=" + b.text).join(" / "),
  ].join("\n");
}
export function catalogMessage(r: Pick<LessonRequest, "doubt" | "metaphors" | "analogyEmphasis">) {
  const pref = requested(r.doubt)
    ? "An analogy was requested."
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
