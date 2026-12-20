import { stagger } from "../../motion";
// Morin, Open Data Structures / OpenStax Introduction to Computer Science
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";

export default spec({
  id: "odometer-binary",
  version: 1,
  tier: "E",
  source: "Morin, Open Data Structures / OpenStax Introduction to Computer Science",
  titleKey: "metaphor.odometer-binary.title",
  areas: ["other", "computing"],
  concepts: ["odometer-binary"],
  triggers: {
    pt: ["sistema binário", "base dois", "base 2", "soma binária", "converter para binário"],
    en: ["binary addition", "binary digits", "base two", "base 2"],
  },
  antiTriggers: { pt: ["vírgula flutuante", "complemento para dois"], en: ["floating point", "two s complement"] },
  holds: ["Binary addition"],
  neverFor: ["floating point,two s complement"],
  parts: [
    { id: "bits", labelKey: "metaphor.odometer-binary.bits.thing", standsFor: "Bits" },
    { id: "case", labelKey: "metaphor.odometer-binary.case.thing", standsFor: "Register" },
  ],
  mapping: [
    {
      thingKey: "metaphor.odometer-binary.bits.thing",
      conceptKey: "metaphor.odometer-binary.bits.concept",
      param: null,
    },
    {
      thingKey: "metaphor.odometer-binary.case.thing",
      conceptKey: "metaphor.odometer-binary.case.concept",
      param: null,
    },
  ],
  breaks: [
    { id: "bound-1", text: "Only unsigned integers.", cardKey: "metaphor.odometer-binary.breaks.bound-1.card" },
    { id: "bound-2", text: "Bits are electronic.", cardKey: "metaphor.odometer-binary.breaks.bound-2.card" },
  ],
  variants: ["standard"],
  actions: [{ id: "add", shows: "add", sets: ["left", "right"], seconds: 3 }],
  params: {
    left: param("count", "", "left", 3, 0, 7, false),
    right: param("count", "", "right", 2, 0, 7, false),
    result: param("count", "", "result", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ result: v.left + v.right }),
  ...compose((state, _a, u) => {
    const v = state.values;
    return [
      p("case", "block", 0, 0, -0.34, [3.54, 1.53, 1.12], 0, true, { look: "faint" }),
      ...seq(4, (i) =>
        p(
          "bits." + i,
          "disc",
          i * 1.03 - 1.54,
          0,
          0,
          [0.78, 4, 0.78],
          [pi * stagger(3 - i, 4, u, 0.55) * (i + 1), 0, pi / 2],
          true,
          {
            label:
              state.items || u < 1
                ? String(((v.left + Math.round(stagger(3 - i, 4, u, 0.55) * v.right)) >> (3 - i)) & 1)
                : undefined,
          },
        ),
      ),
    ];
  }),
});
