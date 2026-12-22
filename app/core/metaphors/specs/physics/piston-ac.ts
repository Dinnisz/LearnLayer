// OpenStax UP2 §15
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";

export default spec({
  id: "piston-ac",
  version: 1,
  tier: "Q",

  areas: ["physicsChemistry", "physics"],
  concepts: ["piston-ac"],
  triggers: {
    pt: [
      "corrente alternada",
      "valor eficaz",
      "tensão eficaz",
      "varia sinusoidalmente",
      "valor máximo da tensão",
      "tensão alternada",
      "tensão sinusoidal",
    ],
    en: ["alternating current", "rms voltage", "rms", "alternating voltage"],
  },
  antiTriggers: { pt: ["trifásico"], en: ["three phase"] },
  holds: ["Alternating current"],
  neverFor: ["three phase"],
  parts: [
    { id: "piston", standsFor: "RMS voltage" },
    { id: "pipe", standsFor: "Frequency" },
    { id: "neck", standsFor: "Mean power" },
  ],
  mapping: [
    { part: "piston", param: "rms" },
    { part: "pipe", param: "f" },
    { part: "neck", param: "power" },
  ],
  breaks: [
    { id: "bound-1", text: "Reactive phase shifts omitted." },
    { id: "bound-2", text: "Water has different inertia." },
  ],
  variants: ["standard"],
  actions: [{ id: "oscillate", shows: "oscillate", sets: ["peak", "f", "R"], seconds: 3 }],
  params: {
    peak: param("voltage", "V", "Vmax", 12, 0, 1e30, false),
    f: param("rate", "Hz", "f", 50, 0, 1e30, false),
    R: param("resistance", "Ω", "R", 4, 1e-8, 1e30, false),
    rms: param("voltage", "V", "Vef", 0, 0, 1e30, true),
    power: param("power", "W", "P", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ rms: v.peak / Math.SQRT2, power: v.peak ** 2 / (2 * v.R) }),
  ...compose((_state, _a, _u, u) => {
    const x = Math.sin(3.5 * pi * u);
    return [
      p("piston", "disc", -1.85 + x * 0.38, 0, 0, [0.67, 1, 0.67], pi / 2),
      p("pipe", "pipe", 0, 0, 0, 1, 0, true, {
        path: [
          [-2.38, 0, 0],
          [0.44, 0, 0],
          [1.3, 0, 0],
          [2.25, 0, 0],
          [2.35, 0.2, 0],
          [2.35, 1.36, 0],
          [2.19, 1.5, 0],
          [-2.12, 1.5, 0],
          [-2.38, 1.31, 0],
          [-2.38, 0, 0],
        ],
      }),
      p("neck", "neck", 1.31, 0, 0, 0.91),
      ...seq(10, (i) =>
        p("pipe.dot" + i, "sphere", -1.46 + i * 0.33 + x * 0.28, 0, 0, 0.12, 0, true, { focused: true }),
      ),
    ];
  }),
});
