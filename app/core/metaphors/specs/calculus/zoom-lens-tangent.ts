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
  source: "OpenStax Calculus 1–3",
  titleKey: "metaphor.zoom-lens-tangent.title",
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
    { id: "lens", labelKey: "metaphor.zoom-lens-tangent.lens.thing", standsFor: "Point" },
    { id: "line", labelKey: "metaphor.zoom-lens-tangent.line.thing", standsFor: "Derivative" },
    { id: "curve", labelKey: "metaphor.zoom-lens-tangent.curve.thing", standsFor: "Function" },
  ],
  mapping: [
    {
      thingKey: "metaphor.zoom-lens-tangent.lens.thing",
      conceptKey: "metaphor.zoom-lens-tangent.lens.concept",
      param: "x",
    },
    {
      thingKey: "metaphor.zoom-lens-tangent.line.thing",
      conceptKey: "metaphor.zoom-lens-tangent.line.concept",
      param: "slope",
    },
    {
      thingKey: "metaphor.zoom-lens-tangent.curve.thing",
      conceptKey: "metaphor.zoom-lens-tangent.curve.concept",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "The corner of the absolute value function at zero persists under magnification.",
      cardKey: "metaphor.zoom-lens-tangent.breaks.bound-1.card",
    },
    { id: "bound-2", text: "Zooming is not a proof.", cardKey: "metaphor.zoom-lens-tangent.breaks.bound-2.card" },
    { id: "bound-3", text: "Linearization is local.", cardKey: "metaphor.zoom-lens-tangent.breaks.bound-3.card" },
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
