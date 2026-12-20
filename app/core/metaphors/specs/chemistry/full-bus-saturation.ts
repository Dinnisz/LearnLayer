import { ramp } from "../../motion";
// OpenStax Chemistry 2e §11
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "full-bus-saturation",
  version: 1,
  tier: "Q",
  source: "OpenStax Chemistry 2e §11",
  titleKey: "metaphor.full-bus-saturation.title",
  areas: ["physicsChemistry", "chemistry"],
  concepts: ["full-bus-saturation"],
  triggers: {
    pt: ["solução saturada", "solubilidade", "solução insaturada"],
    en: ["saturated solution", "solubility"],
  },
  antiTriggers: { pt: ["ião comum"], en: ["common ion"] },
  holds: ["Saturation and solubility"],
  neverFor: ["common ion"],
  parts: [
    { id: "passengers", labelKey: "metaphor.full-bus-saturation.passengers.thing", standsFor: "Dissolved solute" },
    { id: "bus", labelKey: "metaphor.full-bus-saturation.bus.thing", standsFor: "Solubility" },
    { id: "outside", labelKey: "metaphor.full-bus-saturation.outside.thing", standsFor: "Excess" },
  ],
  mapping: [
    {
      thingKey: "metaphor.full-bus-saturation.passengers.thing",
      conceptKey: "metaphor.full-bus-saturation.passengers.concept",
      param: "dissolved",
    },
    {
      thingKey: "metaphor.full-bus-saturation.bus.thing",
      conceptKey: "metaphor.full-bus-saturation.bus.concept",
      param: "S",
    },
    {
      thingKey: "metaphor.full-bus-saturation.outside.thing",
      conceptKey: "metaphor.full-bus-saturation.outside.concept",
      param: "excess",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Gas solubility often falls on heating.",
      cardKey: "metaphor.full-bus-saturation.breaks.bound-1.card",
    },
    {
      id: "bound-2",
      text: "Supersaturated solutions exist.",
      cardKey: "metaphor.full-bus-saturation.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "exchange", shows: "exchange", sets: ["S", "m", "V"], seconds: 3 }],
  params: {
    S: param("dimensionless", "g/L", "S", 360, 0, 1e30, false),
    m: param("dimensionless", "g", "m", 410, 0, 1e30, false),
    V: param("dimensionless", "L", "V", 1, 1e-12, 1e30, false),
    dissolved: param("dimensionless", "g", "dissolved", 0, 0, 1e30, true),
    excess: param("dimensionless", "g", "excess", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ dissolved: Math.min(v.m, v.S * v.V), excess: Math.max(0, v.m - v.S * v.V) }),
  ...compose((state, _a, u) => {
    const v = state.values;
    return [
      p("bus", "block", 0, 0, 0, [3.07, 1.68, 1.14], 0, true, { look: "faint" }),
      ...seq(2, (i) => p("bus." + i, "wheel", i ? 1.32 : -1.32, -1, 0.74, 0.5)),
      ...seq(5, (i) =>
        p(
          "passengers." + i,
          "person",
          i * 0.72 - 1.49 + (i === 4 ? (v.excess > 0 ? ramp(u, 0.13, 0.86) : 1 - ramp(u, 0.1, 0.76) + u) : 0),
          -0.12,
          0,
          0.81,
        ),
      ),
      p(
        "outside",
        "person",
        2.5 - ramp(u, 0.08, 0.8),
        -0.12,
        0.28,
        0.81,
        0,
        v.excess > 0 ? 1 : 1 - ramp(u, 0.55, 0.88),
        { pose: "walk" },
      ),
    ];
  }),
});
