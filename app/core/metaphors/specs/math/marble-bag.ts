import { ramp, pulse } from "../../motion";
// OpenStax Precalculus 2e, Introductory Statistics
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";
import type { Point } from "../../types";

// Where the balls left in the bag lie: a layer on its bottom and one above.
const REST: readonly Point[] = [
  [-0.5, -0.92, 0.2],
  [0, -0.95, 0.5],
  [0.5, -0.92, 0.2],
  [0, -0.95, -0.35],
  [-0.3, -0.5, 0.1],
  [0.3, -0.5, 0.1],
  [0, -0.5, -0.45],
  [0, -0.48, 0.55],
  [0, -0.08, 0],
];
// Up through the neck, over, and down to rest beside the bag.
const drawY = (u: number) => -0.1 + 1.9 * ramp(u, 0, 0.35) - 2.82 * ramp(u, 0.5, 1);
export default spec({
  id: "marble-bag",
  version: 1,
  tier: "E",

  areas: ["math"],
  concepts: ["marble-bag"],
  triggers: {
    pt: [
      "regra de laplace",
      "sem reposição",
      "com reposição",
      "probabilidade condicionada",
      "combinações",
      "saco com bolas",
      "bolas",
      "extração de bolas",
      "bolas azuis",
      "bolas vermelhas",
      "baralho",
    ],
    en: [
      "sampling without replacement",
      "with replacement",
      "conditional probability",
      "combinations",
      "marbles",
      "without replacement",
      "balls",
    ],
  },
  antiTriggers: { pt: ["probabilidade geométrica"], en: ["geometric probability"] },
  holds: ["Sampling and combinations"],
  neverFor: ["geometric probability"],
  parts: [
    { id: "draw", standsFor: "Favourable case" },
    { id: "bag", standsFor: "Sample space" },
    { id: "rest", standsFor: "Possible cases" },
  ],
  mapping: [
    { part: "draw", param: null },
    { part: "bag", param: null },
    { part: "rest", param: null },
  ],
  breaks: [
    { id: "bound-1", text: "Assumes equally likely draws." },
    { id: "bound-2", text: "Many events are not equiprobable." },
  ],
  variants: ["remove", "replace"],
  actions: [{ id: "draw", shows: "draw", sets: ["total", "good"], seconds: 3 }],
  params: {
    total: param("count", "", "total", 8, 2, 100, false),
    good: param("count", "", "good", 3, 1, 100, false),
    probability: param("dimensionless", "", "probability", 0, 0, 1, true),
  },
  calculate: (v, mode) => ({
    probability: (v.good / v.total) * (mode === "replace" ? v.good / v.total : (v.good - 1) / (v.total - 1)),
  }),
  ...compose(
    (state, _a, u) => {
      return [
        // A see-through bag: the balls it still holds are the possible cases of the next draw.
        p("bag", "bag", -0.9, 0, 0, 1.5, 0, 1, {
          look: "faint",
          label:
            u < 1
              ? String(state.values.total - Number(u > 0.31 && (state.variant === "remove" || u < 0.79)))
              : undefined,
        }),
        p("draw", "sphere", -0.9 + 2.3 * ramp(u, 0.3, 1), drawY(u), 0, 0.4),
        p(
          "draw.cueReturn",
          "sphere",
          1.4 - 2.3 * ramp(u, 0.58, 0.96),
          -1.02 + 2.6 * pulse(u, 0.58, 0.96),
          0,
          0.4,
          0,
          state.variant === "replace" ? pulse(u, 0.52, 1) : 0,
        ),
        ...seq(Math.min(REST.length, Math.max(1, Math.round(state.values.total) - 1)), (i) =>
          p("rest." + i, "sphere", -0.9 + REST[i][0], REST[i][1], REST[i][2], 0.4),
        ),
      ];
    },
    () => ({ yaw: 0, pitch: 0.27 }),
  ),
});
