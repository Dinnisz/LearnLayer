import { easeInOut } from "../../motion";
// OpenStax Precalculus 2e, Introductory Statistics
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

const gap = 0.56,
  thick = 0.15 * 1.34,
  tall = 1.21 * 1.15;
/** How far a domino leans on the next one when that one has tilted by `next`: its top edge touches its back. */
const leaning = (next: number) => next + Math.asin((gap * Math.cos(next) - thick) / tall);
/** Every tilt at `u`: the wave's front falls freely until it touches the next; all behind it lean on one another. */
function tilts(n: number, u: number): number[] {
  const wave = Math.min(1, Math.max(0, u)) * n,
    front = Math.min(n - 1, Math.floor(wave)),
    part = wave - front;
  const out = Array.from({ length: n }, () => 0);
  // The last has nothing to lean on: it falls flat.
  out[front] = front === n - 1 ? easeInOut(part) * (Math.PI / 2) : part * leaning(0);
  for (let i = front - 1; i >= 0; i--) out[i] = leaning(out[i + 1]!);
  return out;
}
export default spec({
  id: "dominoes-induction",
  version: 1,
  tier: "E",

  areas: ["math"],
  concepts: ["dominoes-induction"],
  triggers: {
    pt: [
      "indução matemática",
      "passo indutivo",
      "princípio de indução",
      "recorrência",
      "por indução",
      "hipótese de indução",
      "método de indução",
    ],
    en: ["mathematical induction", "inductive step", "recurrence", "by induction", "induction hypothesis"],
  },
  antiTriggers: { pt: ["prova direta"], en: ["direct proof"] },
  holds: ["Mathematical induction"],
  neverFor: ["direct proof"],
  parts: [
    { id: "first", standsFor: "Base case" },
    { id: "row", standsFor: "Inductive step" },
  ],
  mapping: [
    {
      part: "first",
      param: null,
    },
    {
      part: "row",
      param: null,
    },
  ],
  breaks: [
    { id: "bound-1", text: "Natural numbers do not end." },
    {
      id: "bound-2",
      text: "Strong induction may require several earlier cases.",
    },
  ],
  variants: ["standard"],
  actions: [
    { id: "topple", phases: [0, 0.26, 0.42, 0.56, 0.73, 1], shows: "topple", sets: ["n", "first", "step"], seconds: 3 },
  ],
  params: {
    n: param("count", "", "n", 7, 2, 10, false),
    first: param("dimensionless", "", "first", 1, 0, 1e30, false),
    step: param("dimensionless", "", "step", 2, 0, 1e30, false),
    term: param("dimensionless", "", "term", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ term: v.first + (v.n - 1) * v.step }),
  ...compose(
    (state, _a, u) => {
      const v = state.values;
      const fallen = tilts(v.n, u);
      return seq(v.n, (i) => {
        // It turns about its leading bottom edge.
        const a = fallen[i]!,
          edge = (i - (v.n - 1) * 0.5) * gap - 0.3;
        return p(
          i ? "row." + i : "first",
          "block",
          edge - (thick / 2) * Math.cos(a) + (tall / 2) * Math.sin(a),
          -0.7 + (thick / 2) * Math.sin(a) + (tall / 2) * Math.cos(a),
          0,
          [0.15, 1.21, 0.69],
          -a,
        );
      });
    },
    () => ({ yaw: -0.35, pitch: 0.27 }),
  ),
});
