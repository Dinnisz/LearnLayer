import { stagger } from "../../motion";
// OpenStax Precalculus 2e, Introductory Statistics
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "half-cake-series",
  version: 1,
  tier: "Q",
  source: "OpenStax Precalculus 2e, Introductory Statistics",
  titleKey: "metaphor.half-cake-series.title",
  areas: ["math"],
  concepts: ["half-cake-series"],
  triggers: {
    pt: ["série geométrica", "soma infinita", "progressão geométrica convergente", "progressão geométrica"],
    en: ["geometric series", "infinite sum"],
  },
  antiTriggers: { pt: ["alternada", "teste de convergência"], en: ["alternating", "convergence test"] },
  holds: ["Convergent geometric series"],
  neverFor: ["alternating,convergence test"],
  parts: [
    { id: "slice", labelKey: "metaphor.half-cake-series.slice.thing", standsFor: "First term" },
    { id: "cake", labelKey: "metaphor.half-cake-series.cake.thing", standsFor: "Sum" },
    { id: "plate", labelKey: "metaphor.half-cake-series.plate.thing", standsFor: "Partial sum" },
  ],
  mapping: [
    {
      thingKey: "metaphor.half-cake-series.slice.thing",
      conceptKey: "metaphor.half-cake-series.slice.concept",
      param: "a",
    },
    {
      thingKey: "metaphor.half-cake-series.cake.thing",
      conceptKey: "metaphor.half-cake-series.cake.concept",
      param: "sum",
    },
    {
      thingKey: "metaphor.half-cake-series.plate.thing",
      conceptKey: "metaphor.half-cake-series.plate.concept",
      param: "partial",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Vanishing terms do not imply convergence.",
      cardKey: "metaphor.half-cake-series.breaks.bound-1.card",
    },
    {
      id: "bound-2",
      text: "Real cakes cannot be divided forever.",
      cardKey: "metaphor.half-cake-series.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "halve", shows: "halve", sets: ["a", "r", "n"], seconds: 3 }],
  params: {
    a: param("dimensionless", "", "a", 0.5, 0, 1e30, false),
    r: param("dimensionless", "", "r", 0.5, 0, 0.999999, false),
    n: param("count", "", "n", 4, 1, 50, false),
    sum: param("dimensionless", "", "sum", 0, 0, 1e30, true),
    partial: param("dimensionless", "", "partial", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ sum: v.a / (1 - v.r), partial: (v.a * (1 - v.r ** v.n)) / (1 - v.r) }),
  ...compose((state, _a, u) => {
    const v = state.values;
    return [
      p("plate", "disc", 0, -0.62, 0, [3.32, 0.49, 1.91], 0, 1, {
        label: u < 1 ? (v.sum * (1 - v.r ** Math.floor(u * 6))).toFixed(3) : undefined,
      }),
      ...seq(6, (i) => {
        const width = v.r ** i * (1 - v.r);
        return p(
          i ? "cake." + i : "slice",
          "block",
          -2.23 + 4.46 * (1 - v.r ** i + width / 2),
          -0.08 + 0.58 * u * (i === 0 ? 1 : 0),
          i === 0 ? u * 0.91 : 0,
          [3.22 * width, 0.79, 1.3],
          0,
          stagger(i, 6, u, 0.8),
        );
      }),
    ];
  }),
});
