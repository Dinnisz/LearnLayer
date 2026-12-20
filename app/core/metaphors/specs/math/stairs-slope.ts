import { ramp } from "../../motion";
// OpenStax Precalculus 2e, Introductory Statistics
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { pi } from "../../sceneKit";

export default spec({
  id: "stairs-slope",
  version: 1,
  tier: "Q",
  source: "OpenStax Precalculus 2e, Introductory Statistics",
  titleKey: "metaphor.stairs-slope.title",
  areas: ["math"],
  concepts: ["stairs-slope"],
  triggers: {
    pt: ["declive de uma reta", "taxa média de variação", "coeficiente angular"],
    en: ["slope of a line", "average rate of change"],
  },
  antiTriggers: { pt: ["derivada"], en: ["derivative"] },
  holds: ["Slope and average rate"],
  neverFor: ["derivative"],
  parts: [
    { id: "steps", labelKey: "metaphor.stairs-slope.steps.thing", standsFor: "Slope" },
    { id: "rise", labelKey: "metaphor.stairs-slope.rise.thing", standsFor: "Vertical change" },
    { id: "run", labelKey: "metaphor.stairs-slope.run.thing", standsFor: "Horizontal change" },
  ],
  mapping: [
    {
      thingKey: "metaphor.stairs-slope.steps.thing",
      conceptKey: "metaphor.stairs-slope.steps.concept",
      param: "slope",
    },
    { thingKey: "metaphor.stairs-slope.rise.thing", conceptKey: "metaphor.stairs-slope.rise.concept", param: "dy" },
    { thingKey: "metaphor.stairs-slope.run.thing", conceptKey: "metaphor.stairs-slope.run.concept", param: "dx" },
  ],
  breaks: [
    { id: "bound-1", text: "A line is continuous.", cardKey: "metaphor.stairs-slope.breaks.bound-1.card" },
    {
      id: "bound-2",
      text: "On a curve this is only an average.",
      cardKey: "metaphor.stairs-slope.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "measure", shows: "measure", sets: ["dy", "dx"], seconds: 3 }],
  params: {
    dy: param("dimensionless", "", "Δy", 2, -1e8, 1e30, false),
    dx: param("dimensionless", "", "Δx", 4, -1e8, 1e30, false),
    slope: param("dimensionless", "", "m", -1e12, -1e12, 1e30, true),
  },
  calculate: (v, _mode) => ({ slope: v.dy / v.dx }),
  ...compose((state, _a, u) => {
    return [
      p("steps", "stairs", 0, -0.22, 0, 1.63),
      p("rise", "arrow", 1.93, -0.9 + ramp(u, 0, 0.45), 0, 1.12 * ramp(u, 0, 0.45), pi / 2),
      p("run", "arrow", 0, -1.18, 0.98, 2.26 * ramp(u, 0.37, 0.79), 0, 1, {
        label:
          u > 0.74 && u < 1
            ? state.values.dy + " / " + state.values.dx + " = " + state.values.slope?.toPrecision(3)
            : undefined,
      }),
    ];
  }),
});
