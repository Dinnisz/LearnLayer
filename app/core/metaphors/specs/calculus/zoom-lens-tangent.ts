import { ramp } from "../../motion";
// OpenStax Calculus 1–3
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";
import { PlottedFunction } from "../../../illustrations/animated/figureCanvas";
import { derivative } from "../../../illustrations/animated/calculus";
export default spec({
  id: "zoom-lens-tangent",
  version: 1,
  tier: "Q",

  areas: ["math", "calculus"],
  concepts: ["zoom-lens-tangent"],
  triggers: {
    pt: ["reta tangente", "linearização", "diferenciabilidade", "derivada num ponto"],
    en: ["tangent line", "linearization", "differentiability"],
  },
  antiTriggers: { pt: ["integral"], en: ["integral"] },
  holds: ["Tangent and linearization"],
  neverFor: ["integral"],
  parts: [
    { id: "lens", standsFor: "Point" },
    { id: "line", standsFor: "Derivative" },
    { id: "curve", standsFor: "Function" },
  ],
  mapping: [
    {
      part: "lens",
      param: "x",
    },
    {
      part: "line",
      param: "slope",
    },
    {
      part: "curve",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "The corner of the absolute value function at zero persists under magnification.",
    },
    { id: "bound-2", text: "Zooming is not a proof." },
    { id: "bound-3", text: "Linearization is local." },
  ],
  variants: ["square", "sine"],
  actions: [{ id: "zoom", camera: { focus: "lens", dolly: 0.085, orbit: 5 }, shows: "zoom", sets: ["x"], seconds: 3 }],
  params: {
    x: param("dimensionless", "", "x", 0.4, -10, 10, false),
    slope: param("dimensionless", "", "slope", -1e10, -1e10, 1e30, true),
  },
  calculate: (v, mode) => ({
    slope: derivative(PlottedFunction.make(mode === "sine" ? "sin(x)" : "x^2")!, v.x) ?? NaN,
  }),
  ...compose((state, _a, u) => {
    const v = state.values;
    const angle = Math.atan(v.slope);
    return [
      p("lens", "rim", 0, 0, 0.26, 0.56 + 0.87 * u),
      p("lens.handle", "block", 1.43, -1.23, 0.26, [0.94, 0.13, 0.12], -0.72),
      p("line", "arrow", 0, 0, 0.1, 2.4, angle, ramp(u, 0.36, 0.83)),
      ...seq(29, (i) => {
        const t = (i - 14) / 7;
        return p(
          "curve." + i,
          "sphere",
          t * Math.cos(angle),
          t * Math.sin(angle) + 0.26 * t * t * (1 - 0.83 * u),
          0,
          0.117,
        );
      }),
    ];
  }),
});
