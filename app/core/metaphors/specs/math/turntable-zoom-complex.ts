import { stepTime } from "../../motion";
// OpenStax Precalculus 2e, Introductory Statistics
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { pi } from "../../sceneKit";
import { clamp } from "../../spec";
import { ComplexFigures } from "../../../illustrations/complexFigure";
export default spec({
  id: "turntable-zoom-complex",
  version: 1,
  tier: "Q",
  source: "OpenStax Precalculus 2e, Introductory Statistics",
  titleKey: "metaphor.turntable-zoom-complex.title",
  areas: ["math"],
  concepts: ["turntable-zoom-complex"],
  triggers: {
    pt: ["números complexos", "forma trigonométrica", "moivre", "argumento de z"],
    en: ["complex numbers", "polar form", "moivre"],
  },
  antiTriggers: { pt: ["funções complexas"], en: ["complex functions"] },
  holds: ["Complex powers"],
  neverFor: ["complex functions"],
  parts: [
    { id: "arm", labelKey: "metaphor.turntable-zoom-complex.arm.thing", standsFor: "Argument" },
    { id: "turntable", labelKey: "metaphor.turntable-zoom-complex.turntable.thing", standsFor: "Modulus" },
  ],
  mapping: [
    {
      thingKey: "metaphor.turntable-zoom-complex.arm.thing",
      conceptKey: "metaphor.turntable-zoom-complex.arm.concept",
      param: "phase",
    },
    {
      thingKey: "metaphor.turntable-zoom-complex.turntable.thing",
      conceptKey: "metaphor.turntable-zoom-complex.turntable.concept",
      param: "radius",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Addition translates points.",
      cardKey: "metaphor.turntable-zoom-complex.breaks.bound-1.card",
    },
    {
      id: "bound-2",
      text: "Imaginary numbers are well defined.",
      cardKey: "metaphor.turntable-zoom-complex.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "raisePower", shows: "raise power", sets: ["r", "theta", "n"], seconds: 3 }],
  params: {
    r: param("dimensionless", "", "r", 1.2, 1e-9, 1e30, false),
    theta: param("dimensionless", "rad", "θ", 0.8, -100, 1e30, false),
    n: param("count", "", "n", 2, 2, 8, false),
    phase: param("dimensionless", "rad", "arg", -1e10, -1e10, 1e30, true),
    radius: param("dimensionless", "", "radius", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => {
    const z = ComplexFigures.checkedPower({
      name: null,
      pointName: null,
      modulus: v.r,
      argument: v.theta,
      power: v.n,
      modulusText: null,
      argumentText: null,
      resultModulus: null,
      resultArgument: null,
    });
    return { radius: z?.modulus ?? NaN, phase: z?.argument ?? NaN };
  },
  ...compose((state, _a, u) => {
    const v = state.values;
    const t = v.theta * (1 + (v.n - 1) * stepTime(u, Math.abs(v.n - 1))),
      r = clamp(v.r ** (1 + (v.n - 1) * stepTime(u, Math.abs(v.n - 1))), 0.23, 1.83);
    return [
      p("turntable", "disc", 0, -0.17, 0, 2.47),
      p("arm", "arrow", r * 0.5 * Math.cos(t), 0.17, -r * 0.5 * Math.sin(t), r / 1.7, [0, t, 0]),
      p("arm.lens", "rim", r * Math.cos(t), 0.29, -r * Math.sin(t), 0.38, [pi / 2, 0, 0]),
    ];
  }),
});
