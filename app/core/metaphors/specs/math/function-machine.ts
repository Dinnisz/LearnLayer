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
  source: "OpenStax Precalculus 2e, Introductory Statistics",
  titleKey: "metaphor.function-machine.title",
  areas: ["math"],
  concepts: ["function-machine"],
  triggers: {
    pt: ["função composta", "composição de funções", "função inversa", "domínio de uma função"],
    en: ["function composition", "inverse function", "domain of a function"],
  },
  antiTriggers: { pt: ["continuidade", "limites"], en: ["continuity", "limits"] },
  holds: ["Function composition"],
  neverFor: ["continuity,limits"],
  parts: [
    { id: "input", labelKey: "metaphor.function-machine.input.thing", standsFor: "Argument" },
    { id: "machine", labelKey: "metaphor.function-machine.machine.thing", standsFor: "Function" },
    { id: "output", labelKey: "metaphor.function-machine.output.thing", standsFor: "Image" },
  ],
  mapping: [
    {
      thingKey: "metaphor.function-machine.input.thing",
      conceptKey: "metaphor.function-machine.input.concept",
      param: null,
    },
    {
      thingKey: "metaphor.function-machine.machine.thing",
      conceptKey: "metaphor.function-machine.machine.concept",
      param: null,
    },
    {
      thingKey: "metaphor.function-machine.output.thing",
      conceptKey: "metaphor.function-machine.output.concept",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Only injective functions have inverses on their image.",
      cardKey: "metaphor.function-machine.breaks.bound-1.card",
    },
    {
      id: "bound-2",
      text: "A function always returns the same image.",
      cardKey: "metaphor.function-machine.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "compose", shows: "compose", sets: ["input"], seconds: 3 }],
  params: {
    input: param("dimensionless", "", "input", 2, -1e8, 1e30, false),
    output: param("dimensionless", "", "output", -1e20, -1e20, 1e30, true),
  },
  calculate: (v, _mode) => ({ output: apply("2*x+1", "x^2", v.input) }),
  ...compose((_state, _a, u) => {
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
