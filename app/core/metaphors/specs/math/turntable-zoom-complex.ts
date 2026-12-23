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

  areas: ["math"],
  concepts: ["turntable-zoom-complex"],
  triggers: {
    pt: [
      "números complexos",
      "forma trigonométrica",
      "moivre",
      "argumento de z",
      "número complexo",
      "módulo e o argumento",
      "módulo e argumento",
      "de moivre",
      "potência de um complexo",
      "plano complexo",
    ],
    en: ["complex numbers", "polar form", "moivre", "complex number", "modulus", "argument", "de moivre"],
  },
  antiTriggers: { pt: ["funções complexas"], en: ["complex functions"] },
  holds: ["Complex powers"],
  neverFor: ["complex functions"],
  parts: [
    { id: "arm", standsFor: "Argument" },
    { id: "turntable", standsFor: "Modulus" },
  ],
  mapping: [
    {
      part: "arm",
      param: "phase",
    },
    {
      part: "turntable",
      param: "radius",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Addition translates points.",
    },
    {
      id: "bound-2",
      text: "Imaginary numbers are well defined.",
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
