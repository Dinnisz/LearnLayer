import { stagger, phase, ramp } from "../../motion";
// OpenStax Calculus 1–3
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";
import { PlottedFunction } from "../../../illustrations/animated/figureCanvas";
import { integral } from "../../../illustrations/animated/calculus";
export default spec({
  id: "cart-in-wind",
  version: 1,
  tier: "Q",

  areas: ["math", "calculus", "physicsChemistry", "physics"],
  concepts: ["cart-in-wind"],
  triggers: {
    pt: [
      "integral de linha",
      "campo conservativo",
      "trabalho de um campo",
      "trabalho realizado",
      "trabalho da força",
      "trabalho de uma força",
      "trabalho do peso",
      "força constante",
    ],
    en: ["line integral", "conservative field", "work integral", "work done", "work of a force"],
  },
  antiTriggers: { pt: ["fluxo"], en: ["flux"] },
  holds: ["Work and line integrals"],
  neverFor: ["flux"],
  parts: [
    { id: "cart", standsFor: "Work" },
    { id: "wind", standsFor: "Force" },
    { id: "path", standsFor: "Distance" },
  ],
  mapping: [
    { part: "cart", param: "work" },
    { part: "wind", param: "F" },
    { part: "path", param: "d" },
  ],
  breaks: [
    { id: "bound-1", text: "Wind depends on relative velocity." },
    { id: "bound-2", text: "Work may depend on the path." },
  ],
  variants: ["uniform"],
  actions: [{ id: "push", shows: "push", sets: ["F", "d", "angle"], seconds: 3 }],
  params: {
    F: param("dimensionless", "N", "F", 3, -1e8, 1e30, false),
    d: param("length", "m", "d", 4, 0, 1e30, false),
    angle: param("angle", "°", "θ", 35, 0, 180, false),
    work: param("energy", "J", "W", -1e20, -1e20, 1e30, true),
  },
  calculate: (v, _mode) => ({
    work: integral(PlottedFunction.make(String(v.F * Math.cos((v.angle * pi) / 180)))!, 0, v.d) ?? NaN,
  }),
  ...compose((state, _a, u) => {
    const v = state.values;
    return [
      p("cart", "cart", -2 + 4 * phase(u, 0.08, 1) ** 2, -0.28, 0, 0.87),
      p("path.cueWork", "angle", 0, 0, 0.47, 1, 0, ramp(u, 0.06, 0.18) * (1 - ramp(u, 0.88, 1)), {
        draw: u * u,
        path: [
          [-2, -1.34, 0],
          [2, -1.34 + Math.tanh(v.work), 0],
        ],
        focused: true,
      }),
      p("path", "road", 0, -0.86, 0, 2.08),
      ...seq(6, (i) =>
        p("wind." + i, "arrow", i * 0.86 - 2.1, 1.06, 0, 0.58, (v.angle * pi) / 180, stagger(i, 6, u, 0.5)),
      ),
    ];
  }),
});
