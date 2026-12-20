import { ramp, pulse } from "../../motion";
// OpenStax Precalculus 2e, Introductory Statistics
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";

export default spec({
  id: "marble-bag",
  version: 1,
  tier: "E",
  source: "OpenStax Precalculus 2e, Introductory Statistics",
  titleKey: "metaphor.marble-bag.title",
  areas: ["math"],
  concepts: ["marble-bag"],
  triggers: {
    pt: ["regra de laplace", "sem reposição", "com reposição", "probabilidade condicionada", "combinações"],
    en: ["sampling without replacement", "with replacement", "conditional probability", "combinations"],
  },
  antiTriggers: { pt: ["probabilidade geométrica"], en: ["geometric probability"] },
  holds: ["Sampling and combinations"],
  neverFor: ["geometric probability"],
  parts: [
    { id: "draw", labelKey: "metaphor.marble-bag.draw.thing", standsFor: "Favourable case" },
    { id: "bag", labelKey: "metaphor.marble-bag.bag.thing", standsFor: "Sample space" },
    { id: "rest", labelKey: "metaphor.marble-bag.rest.thing", standsFor: "Possible cases" },
  ],
  mapping: [
    { thingKey: "metaphor.marble-bag.draw.thing", conceptKey: "metaphor.marble-bag.draw.concept", param: null },
    { thingKey: "metaphor.marble-bag.bag.thing", conceptKey: "metaphor.marble-bag.bag.concept", param: null },
    { thingKey: "metaphor.marble-bag.rest.thing", conceptKey: "metaphor.marble-bag.rest.concept", param: null },
  ],
  breaks: [
    { id: "bound-1", text: "Assumes equally likely draws.", cardKey: "metaphor.marble-bag.breaks.bound-1.card" },
    { id: "bound-2", text: "Many events are not equiprobable.", cardKey: "metaphor.marble-bag.breaks.bound-2.card" },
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
  ...compose((state, _a, u) => {
    return [
      p("bag", "bag", -1.21, 0, 0, 1.5, 0, 1, {
        label:
          u < 1 ? String(state.values.total - Number(u > 0.31 && (state.variant === "remove" || u < 0.79))) : undefined,
      }),
      p("draw", "sphere", -1.12 + 3 * u, 0.48 + 1.16 * Math.sin(pi * u), 0, 0.46),
      p(
        "draw.cueReturn",
        "sphere",
        1.88 - 3 * ramp(u, 0.58, 0.96),
        0.48 + pulse(u, 0.58, 0.96),
        0,
        0.46,
        0,
        state.variant === "replace" ? pulse(u, 0.52, 1) : 0,
      ),
      ...seq(7, (i) => p("rest." + i, "sphere", 0.77 + (i % 4) * 0.54, -0.48, Math.floor(i / 4) * 0.58, 0.35)),
    ];
  }),
});
