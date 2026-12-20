import { stagger, ramp } from "../../motion";
// Morin, Open Data Structures / OpenStax Introduction to Computer Science
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";
import { recursionTrace } from "../../../illustrations/animated/loops";
export default spec({
  id: "russian-dolls-recursion",
  version: 1,
  tier: "E",
  source: "Morin, Open Data Structures / OpenStax Introduction to Computer Science",
  titleKey: "metaphor.russian-dolls-recursion.title",
  areas: ["other", "computing"],
  concepts: ["russian-dolls-recursion"],
  triggers: {
    pt: ["recursão", "função recursiva", "caso base", "fatorial"],
    en: ["recursion", "recursive function", "base case", "factorial"],
  },
  antiTriggers: { pt: ["iteração simples"], en: ["simple iteration"] },
  holds: ["Recursive calls"],
  neverFor: ["simple iteration"],
  parts: [
    { id: "dolls", labelKey: "metaphor.russian-dolls-recursion.dolls.thing", standsFor: "Calls" },
    { id: "core", labelKey: "metaphor.russian-dolls-recursion.core.thing", standsFor: "Base case" },
  ],
  mapping: [
    {
      thingKey: "metaphor.russian-dolls-recursion.dolls.thing",
      conceptKey: "metaphor.russian-dolls-recursion.dolls.concept",
      param: null,
    },
    {
      thingKey: "metaphor.russian-dolls-recursion.core.thing",
      conceptKey: "metaphor.russian-dolls-recursion.core.concept",
      param: null,
    },
  ],
  breaks: [
    { id: "bound-1", text: "Recursion may branch.", cardKey: "metaphor.russian-dolls-recursion.breaks.bound-1.card" },
    {
      id: "bound-2",
      text: "Without a base case calls may never end.",
      cardKey: "metaphor.russian-dolls-recursion.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "unpack", shows: "unpack", sets: ["n"], seconds: 3 }],
  params: {
    n: param("count", "", "n", 4, 1, 6, false),
    result: param("dimensionless", "", "result", 0, 0, 1e30, true),
    depth: param("dimensionless", "", "depth", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => {
    const trace = recursionTrace("factorial", v.n)!;
    return { result: trace.calls[0].result, depth: trace.calls.length };
  },
  ...compose((state, _a, u) => {
    const v = state.values;
    return seq(v.depth, (i) => {
      const s = 1.09 - 0.13 * i,
        x = (i - (v.depth - 1) * 0.5) * Math.min(1.3, 5 / v.depth) * ramp(u, 0.04, 0.62);
      return [
        p("dolls." + i, "sphere", x, -0.33, 0, [s, 1.38 * s, s]),
        p(
          i === v.depth - 1 ? "core" : "dolls.head" + i,
          "sphere",
          x,
          -0.33 +
            1.01 * s +
            0.57 * (stagger(i, v.depth, ramp(u, 0, 0.52)) - stagger(v.depth - i - 1, v.depth, ramp(u, 0.52, 1))),
          0,
          0.68 * s,
        ),
      ];
    }).flat();
  }),
});
