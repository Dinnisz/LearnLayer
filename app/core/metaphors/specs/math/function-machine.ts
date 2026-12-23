import { ramp, pulse } from "../../motion";
// OpenStax Precalculus 2e, Introductory Statistics
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { PlottedFunction } from "../../../illustrations/animated/figureCanvas";
export function apply(f: string, g: string, input: number) {
  return PlottedFunction.make(f)?.value(PlottedFunction.make(g)?.value(input) ?? NaN) ?? NaN;
}
export default spec({
  id: "function-machine",
  version: 1,
  tier: "E",

  areas: ["math"],
  concepts: ["function-machine"],
  triggers: {
    pt: [
      "função composta",
      "composição de funções",
      "função inversa",
      "domínio de uma função",
      "f∘g",
      "f o g",
      "dadas as funções",
    ],
    en: [
      "function composition",
      "inverse function",
      "domain of a function",
      "composite function",
      "composition of functions",
    ],
  },
  antiTriggers: { pt: ["continuidade", "limites"], en: ["continuity", "limits"] },
  holds: ["Function composition"],
  neverFor: ["continuity,limits"],
  parts: [
    { id: "input", standsFor: "Argument" },
    { id: "machine", standsFor: "Function" },
    { id: "output", standsFor: "Image" },
  ],
  mapping: [
    {
      part: "input",
      param: null,
    },
    {
      part: "machine",
      param: null,
    },
    {
      part: "output",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Only injective functions have inverses on their image.",
    },
    {
      id: "bound-2",
      text: "A function always returns the same image.",
    },
  ],
  variants: ["standard"],
  actions: [
    { id: "compose", shows: "compose", sets: ["input"], seconds: 3 },
    {
      id: "inverse",
      shows: "run it backwards: the output goes in, the input comes back out",
      sets: [],
      seconds: 3,
    },
  ],
  params: {
    input: param("dimensionless", "", "input", 2, -1e8, 1e30, false),
    output: param("dimensionless", "", "output", -1e20, -1e20, 1e30, true),
  },
  calculate: (v, _mode) => ({ output: apply("2*x+1", "x^2", v.input) }),
  ...compose((_state, action, raw) => {
    // inverse: the same pieces, the film played backwards; the gear turns the other way.
    const inverse = action === "inverse",
      u = inverse ? 1 - raw : raw;
    return [
      p("input", "sphere", -2.41 + 2 * ramp(u, 0, 0.46), 0.46, 0, 0.34, 0, 1 - ramp(u, 0.35, 0.47)),
      p("machine", "factory", 0, 0, 0, 1.28),
      p("machine.gear", "gear", 0, -0.13, 0.77, 0.59, 6 * u),
      p("output", "block", 0.41 + 1.94 * ramp(u, 0.47, 0.97), -0.37, 0, 0.47, 0, ramp(u, 0.43, 0.57)),
      p("machine.cueSecond", "factory", 1.94, -0.1, 0, 0.62, 0, pulse(u, 0.23, 1)),
      p("output.slide", "ramp", 1.86, -0.78, 0, 0.74, -0.49),
    ];
  }),
});
