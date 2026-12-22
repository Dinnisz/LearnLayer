import { ramp } from "../../motion";
// OpenStax Precalculus 2e, Introductory Statistics
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { pi } from "../../sceneKit";

export default spec({
  id: "stairs-slope",
  version: 1,
  tier: "Q",

  areas: ["math"],
  concepts: ["stairs-slope"],
  triggers: {
    pt: [
      "declive de uma reta",
      "taxa média de variação",
      "coeficiente angular",
      "declive",
      "taxa média",
      "inclinação da reta",
      "variação média",
      "inclinação",
    ],
    en: ["slope of a line", "average rate of change", "slope", "gradient of the line", "average rate", "gradient"],
  },
  antiTriggers: { pt: ["derivada"], en: ["derivative"] },
  holds: ["Slope and average rate"],
  neverFor: ["derivative"],
  parts: [
    { id: "steps", standsFor: "Slope" },
    { id: "rise", standsFor: "Vertical change" },
    { id: "run", standsFor: "Horizontal change" },
  ],
  mapping: [
    {
      part: "steps",
      param: "slope",
    },
    { part: "rise", param: "dy" },
    { part: "run", param: "dx" },
  ],
  breaks: [
    { id: "bound-1", text: "A line is continuous." },
    {
      id: "bound-2",
      text: "On a curve this is only an average.",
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
  ...compose(
    (state, _a, u) => {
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
    },
    () => ({ yaw: -0.2, pitch: 0.27 }),
  ),
});
