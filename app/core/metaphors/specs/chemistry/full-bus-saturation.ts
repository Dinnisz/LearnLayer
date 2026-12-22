import { ramp } from "../../motion";
// OpenStax Chemistry 2e §11
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "full-bus-saturation",
  version: 1,
  tier: "Q",

  areas: ["physicsChemistry", "chemistry"],
  concepts: ["full-bus-saturation"],
  triggers: {
    pt: [
      "solução saturada",
      "solubilidade",
      "solução insaturada",
      "saturada",
      "por dissolver",
      "solubilidade do",
      "precipitado",
      "corpo de fundo",
    ],
    en: ["saturated solution", "solubility", "saturated", "undissolved"],
  },
  antiTriggers: { pt: ["ião comum"], en: ["common ion"] },
  holds: ["Saturation and solubility"],
  neverFor: ["common ion"],
  parts: [
    { id: "passengers", standsFor: "Dissolved solute" },
    { id: "bus", standsFor: "Solubility" },
    { id: "outside", standsFor: "Excess" },
  ],
  mapping: [
    {
      part: "passengers",
      param: "dissolved",
    },
    {
      part: "bus",
      param: "S",
    },
    {
      part: "outside",
      param: "excess",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Gas solubility often falls on heating.",
    },
    {
      id: "bound-2",
      text: "Supersaturated solutions exist.",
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
  ...compose(
    (state, _a, u) => {
      const v = state.values;
      return [
        p("bus", "block", 0, 0, 0, [3.07, 1.68, 1.14], 0, true, { look: "faint" }),
        ...seq(2, (i) => p("bus." + i, "wheel", i ? 1.32 : -1.32, -1, 0.74, 0.5)),
        ...seq(5, (i) =>
          p(
            "passengers." + i,
            "person",
            // Saturated: the last seat is taken first, and only then does one more passenger find the bus full.
            i * 0.6 - 1.2 + (i === 4 ? (v.excess > 0 ? 1.3 * (1 - ramp(u, 0, 0.3)) : 1 - ramp(u, 0.1, 0.76) + u) : 0),
            -0.12,
            0,
            0.81,
          ),
        ),
        p(
          "outside",
          "person",
          v.excess > 0 ? 3.5 - 0.95 * ramp(u, 0.3, 0.62) : 2.5 - ramp(u, 0.08, 0.8),
          -0.12,
          0.28,
          0.81,
          0,
          v.excess > 0 ? 1 : 1 - ramp(u, 0.55, 0.88),
          { pose: "walk" },
        ),
      ];
    },
    () => ({ yaw: -0.12, pitch: 0.27 }),
  ),
});
