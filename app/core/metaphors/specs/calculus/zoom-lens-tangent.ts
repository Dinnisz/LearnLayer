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
    pt: [
      "reta tangente",
      "linearização",
      "diferenciabilidade",
      "derivada num ponto",
      "tangente ao gráfico",
      "reta tangente ao gráfico",
      "equação da tangente",
      "derivada de f no ponto",
      "declive da reta tangente",
    ],
    en: ["tangent line", "linearization", "differentiability", "tangent to the graph", "derivative at a point"],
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
  actions: [
    { id: "zoom", camera: { focus: "lens", dolly: 0.085, orbit: 5 }, shows: "zoom", sets: ["x"], seconds: 3 },
    {
      id: "secant",
      phases: [0, 0.15, 0.9, 1],
      shows: "a secant through two points turns into the tangent as the second point slides in",
      sets: [],
      seconds: 3.5,
    },
  ],
  params: {
    x: param("dimensionless", "", "x", 0.4, -10, 10, false),
    slope: param("dimensionless", "", "slope", -1e10, -1e10, 1e30, true),
  },
  calculate: (v, mode) => ({
    slope: derivative(PlottedFunction.make(mode === "sine" ? "sin(x)" : "x^2")!, v.x) ?? NaN,
  }),
  ...compose((state, action, raw) => {
    const v = state.values;
    const angle = Math.atan(v.slope);
    // secant: no zoom. Q slides along the curve to P; the line through both has slope tan(angle) + 0.26 h / cos(angle)
    // in the figure's frame, which is the tangent's when h reaches 0.
    const secant = action === "secant",
      u = secant ? 0 : raw,
      h = 1.25 * (1 - ramp(raw, 0.15, 0.9)),
      curve = (t: number) => [t * Math.cos(angle), t * Math.sin(angle) + 0.26 * t * t * (1 - 0.83 * u)] as const,
      q = curve(h),
      tilt = secant ? Math.atan2(Math.sin(angle) + 0.26 * h, Math.cos(angle)) : angle;
    return [
      p("line.cueP", "sphere", 0, 0, 0.12, 0.2, 0, secant ? ramp(raw, 0, 0.1) : 0),
      p("line.cueQ", "sphere", q[0], q[1], 0.12, 0.2, 0, secant ? ramp(raw, 0, 0.1) * (1 - ramp(raw, 0.9, 1)) : 0),
      p("lens", "rim", 0, 0, 0.26, 0.56 + 0.87 * u, 0, secant ? 1 - ramp(raw, 0, 0.1) : 1),
      p("lens.handle", "block", 1.43, -1.23, 0.26, [0.94, 0.13, 0.12], -0.72, secant ? 1 - ramp(raw, 0, 0.1) : 1),
      p("line", "arrow", 0, 0, 0.1, 2.4, tilt, secant ? ramp(raw, 0, 0.12) : ramp(u, 0.36, 0.83)),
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
