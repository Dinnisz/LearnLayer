import { ramp, mix } from "../../motion";
// Morin, Open Data Structures / OpenStax Introduction to Computer Science
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";
import { applyOp } from "../../../illustrations/animated/logic";
export default spec({
  id: "light-switches-logic",
  version: 1,
  tier: "E",
  source: "Morin, Open Data Structures / OpenStax Introduction to Computer Science",
  titleKey: "metaphor.light-switches-logic.title",
  areas: ["other", "computing"],
  concepts: ["light-switches-logic"],
  triggers: {
    pt: ["porta lógica", "tabela de verdade", "conjunção", "disjunção", "operador lógico"],
    en: ["logic gate", "truth table", "conjunction", "disjunction", "boolean operator"],
  },
  antiTriggers: { pt: ["sequencial"], en: ["sequential"] },
  holds: ["Boolean gates"],
  neverFor: ["sequential"],
  parts: [
    { id: "lamp", labelKey: "metaphor.light-switches-logic.lamp.thing", standsFor: "Output" },
    { id: "switch", labelKey: "metaphor.light-switches-logic.switch.thing", standsFor: "Inputs" },
    { id: "base", labelKey: "metaphor.light-switches-logic.base.thing", standsFor: "Operation" },
  ],
  mapping: [
    {
      thingKey: "metaphor.light-switches-logic.lamp.thing",
      conceptKey: "metaphor.light-switches-logic.lamp.concept",
      param: null,
    },
    {
      thingKey: "metaphor.light-switches-logic.switch.thing",
      conceptKey: "metaphor.light-switches-logic.switch.concept",
      param: null,
    },
    {
      thingKey: "metaphor.light-switches-logic.base.thing",
      conceptKey: "metaphor.light-switches-logic.base.concept",
      param: null,
    },
  ],
  breaks: [
    { id: "bound-1", text: "Real gates need power.", cardKey: "metaphor.light-switches-logic.breaks.bound-1.card" },
    { id: "bound-2", text: "Signals take time.", cardKey: "metaphor.light-switches-logic.breaks.bound-2.card" },
  ],
  variants: ["and", "or", "not"],
  actions: [{ id: "toggle", phases: [0, 0.4, 0.69, 1], shows: "toggle", sets: ["A", "B"], seconds: 3 }],
  params: {
    A: param("count", "", "A", 1, 0, 1, false),
    B: param("count", "", "B", 1, 0, 1, false),
    output: param("count", "", "output", 0, 0, 1e30, true),
  },
  calculate: (v, mode) => ({
    output: Number(mode === "not" ? !v.A : applyOp(mode === "and" ? "and" : "or", !!v.A, !!v.B)),
  }),
  ...compose((state, _a, _u, t) => {
    const v = state.values;
    const mode = state.variant;
    return [
      p(
        "lamp",
        "sphere",
        1.24,
        0.45,
        0,
        v.output ? mix(0.4, 0.78, ramp(t, 0.45, 0.68)) : 0.4,
        0,
        v.output ? 0.26 + 0.74 * ramp(t, 0.45, 0.68) : 1,
        {
          look: v.output ? "accent" : "detail",
        },
      ),
      p("base", "block", 0, -0.55, 0, [3.36, 0.29, 1.6]),
      p("base.stem", "disc", 1.24, -0.31, 0, [0.48, 1.94, 0.48]),
      ...seq(mode === "not" ? 1 : 2, (i) =>
        p("switch." + i, "lever", -1.44 + i * 1.15, 0.04, 0, 0.54, (i ? v.B : v.A) * ramp(t, 0.16, 0.4) * 0.71),
      ),
    ];
  }),
});
