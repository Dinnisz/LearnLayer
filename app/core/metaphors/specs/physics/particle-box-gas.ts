import { phase, ramp, spring } from "../../motion";
// OpenStax UP2 §2
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "particle-box-gas",
  version: 1,
  tier: "Q",
  source: "OpenStax UP2 §2",
  titleKey: "metaphor.particle-box-gas.title",
  areas: ["physicsChemistry", "physics"],
  concepts: ["particle-box-gas"],
  triggers: {
    pt: ["gases ideais", "gás ideal", "lei de boyle", "lei de charles", "pv nrt"],
    en: ["ideal gas", "boyle", "charles law"],
  },
  antiTriggers: { pt: ["mudança de fase"], en: ["phase change"] },
  holds: ["Ideal gas law"],
  neverFor: ["phase change"],
  parts: [
    { id: "piston", labelKey: "metaphor.particle-box-gas.piston.thing", standsFor: "Pressure" },
    { id: "box", labelKey: "metaphor.particle-box-gas.box.thing", standsFor: "Volume" },
    { id: "gas", labelKey: "metaphor.particle-box-gas.gas.thing", standsFor: "Temperature" },
  ],
  mapping: [
    {
      thingKey: "metaphor.particle-box-gas.piston.thing",
      conceptKey: "metaphor.particle-box-gas.piston.concept",
      param: "P",
    },
    {
      thingKey: "metaphor.particle-box-gas.box.thing",
      conceptKey: "metaphor.particle-box-gas.box.concept",
      param: "V",
    },
    {
      thingKey: "metaphor.particle-box-gas.gas.thing",
      conceptKey: "metaphor.particle-box-gas.gas.concept",
      param: "T",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Fails at high pressure and low temperature.",
      cardKey: "metaphor.particle-box-gas.breaks.bound-1.card",
    },
    {
      id: "bound-2",
      text: "Only a few particles are drawn.",
      cardKey: "metaphor.particle-box-gas.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [
    { id: "compress", shows: "compress", sets: ["V", "n", "T"], seconds: 3 },
    // The step that teaches: warmer gas moves faster and pushes the piston back up.
    { id: "heat", shows: "heat the gas", sets: [], seconds: 3 },
  ],
  params: {
    V: param("volume", "m³", "V", 0.024, 1e-12, 1e30, false),
    n: param("dimensionless", "mol", "n", 1, 1e-12, 1e30, false),
    T: param("dimensionless", "K", "T", 290, 1e-12, 1e30, false),
    P: param("dimensionless", "Pa", "P", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ P: (v.n * 8.314462618 * v.T) / v.V }),
  ...compose((state, action, u, t) => {
    const warming = action === "heat";
    const rise = warming ? spring(phase(u, 0.2, 1)) : 0;
    const top = warming ? 0.18 + 0.55 * rise : 1.18 - u,
      // Heated, the particles cover more ground in the same time: they move faster.
      bounce = warming ? t * (0.8 + 1.6 * t) : t * (0.46 + 0.54 * t),
      pressure = spring(phase(u, 0.09, 1));
    return [
      // heat: the hob under the box, in the scene's one blue while it warms the gas.
      p("box.cueHeat", "block", 0, -1.33, 0, [2.2, 0.08, 1.4], 0, warming ? ramp(u, 0, 0.15) : 0, { look: "accent" }),
      p("box", "block", 0, 0, 0, [2.7, 2.35, 1.9], 0, true, { look: "faint" }),
      p("piston.cueGauge", "gauge", 2.21, 0.38, 0, 0.62, 0, warming ? 0 : ramp(u, 0, 0.1) * (1 - ramp(u, 0.9, 1)), {
        label: u < 1 ? Math.round(pressure * state.values.P) + " Pa" : undefined,
      }),
      p(
        "piston.cuePointer",
        "block",
        2.21,
        0.38,
        0.13,
        [0.46, 0.04, 0.04],
        1.6 - 2.6 * pressure,
        warming ? 0 : ramp(u, 0, 0.1) * (1 - ramp(u, 0.9, 1)),
        { focused: true },
      ),
      p("piston", "block", 0, top, 0, [2.68, 0.14, 1.84]),
      p("piston.handle", "block", 0, top + 0.61, 0, [0.21, 1, 0.21]),
      ...seq(24, (i) =>
        p(
          "gas." + i,
          "sphere",
          1.58 * Math.sin(i * 9 + bounce * 8),
          -1 + (top + 0.76) * Math.abs(Math.cos(i * 13 + bounce * 8)),
          Math.cos(i * 7 + bounce * 9) * 0.86,
          0.18,
        ),
      ),
    ];
  }),
});
