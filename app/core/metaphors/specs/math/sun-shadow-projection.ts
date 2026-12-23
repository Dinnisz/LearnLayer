// OpenStax Precalculus 2e, Introductory Statistics
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";

export default spec({
  id: "sun-shadow-projection",
  version: 1,
  tier: "Q",

  areas: ["math"],
  concepts: ["sun-shadow-projection"],
  triggers: {
    pt: [
      "produto escalar",
      "projeção ortogonal",
      "projeção escalar",
      "produto interno",
      "u·v",
      "ângulo entre os vetores",
      "formam um ângulo",
    ],
    en: ["dot product", "orthogonal projection", "scalar product", "projection"],
  },
  antiTriggers: { pt: ["produto vetorial"], en: ["cross product"] },
  holds: ["Scalar product and projection"],
  neverFor: ["cross product"],
  parts: [
    { id: "shadow", standsFor: "Projection" },
    { id: "pole", standsFor: "Norm" },
    { id: "sun", standsFor: "Angle" },
  ],
  mapping: [
    {
      part: "shadow",
      param: "projection",
    },
    {
      part: "pole",
      param: "length",
    },
    {
      part: "sun",
      param: "angle",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Scalar projections can be negative.",
    },
    {
      id: "bound-2",
      text: "A nearby source distorts the shadow.",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "project", shows: "project", sets: ["length", "b", "angle"], seconds: 3 }],
  params: {
    length: param("dimensionless", "", "u", 2, 0, 1e30, false),
    b: param("dimensionless", "", "v", 3, 0, 1e30, false),
    angle: param("angle", "°", "θ", 45, 0, 180, false),
    dot: param("dimensionless", "", "dot", -1e30, -1e30, 1e30, true),
    projection: param("dimensionless", "", "projection", -1e30, -1e30, 1e30, true),
  },
  calculate: (v, _mode) => ({
    dot: v.length * v.b * Math.cos((v.angle * pi) / 180),
    projection: v.length * Math.cos((v.angle * pi) / 180),
  }),
  ...compose((state, _a, u) => {
    const v = state.values;
    const t = ((v.angle * pi) / 180) * u;
    return [
      p("pole", "block", Math.cos(t) - 0.9, Math.sin(t) - 0.61, 0, [1.49, 0.07, 0.07], t),
      p("shadow", "arrow", Math.cos(t) - 0.9, -0.65, 0, Math.abs(1.18 * Math.cos(t)), Math.cos(t) < 0 ? pi : 0),
      ...seq(4, (i) =>
        p("sun." + i, "arrow", -0.91 + i * 0.47 - 1.25 * (1 - u), 0.65, 0, 1.4, -pi / 2 + 0.4 * (1 - u)),
      ),
      p("shadow.ground", "block", 0, -0.78, 0, [3.85, 0.07, 1.42], 0, true, { look: "faint" }),
    ];
  }),
});
