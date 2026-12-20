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
  actions: [{ id: "compress", shows: "compress", sets: ["V", "n", "T"], seconds: 3 }],
  params: {
    V: param("volume", "m³", "V", 0.024, 1e-12, 1e30, false),
    n: param("dimensionless", "mol", "n", 1, 1e-12, 1e30, false),
    T: param("dimensionless", "K", "T", 290, 1e-12, 1e30, false),
    P: param("dimensionless", "Pa", "P", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ P: (v.n * 8.314462618 * v.T) / v.V }),
  ...compose((state, _a, u, t) => {
    const top = 1.18 - u,
      bounce = t * (0.46 + 0.54 * t),
      pressure = spring(phase(u, 0.09, 1));
    return [
      p("box", "block", 0, 0, 0, [2.7, 2.35, 1.9], 0, true, { look: "faint" }),
      p("piston.cueGauge", "gauge", 2.21, 0.38, 0, 0.62, 0, ramp(u, 0, 0.1) * (1 - ramp(u, 0.9, 1)), {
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
        ramp(u, 0, 0.1) * (1 - ramp(u, 0.9, 1)),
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
