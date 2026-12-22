import { stagger, ramp, pulse } from "../../motion";
// OpenStax Introduction to Philosophy, cap. 5
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "bridge-argument",
  version: 1,
  tier: "I",

  areas: ["other", "logic"],
  concepts: ["bridge-argument"],
  triggers: {
    pt: [
      "validade de um argumento",
      "premissas",
      "argumento dedutivo",
      "argumento indutivo",
      "argumento é válido",
      "argumento válido",
      "premissa",
      "modus ponens",
      "modus tollens",
      "conclusão do argumento",
      "validade",
      "solidez",
    ],
    en: [
      "premises",
      "deductive argument",
      "inductive argument",
      "valid argument",
      "premise",
      "modus ponens",
      "soundness",
    ],
  },
  antiTriggers: { pt: ["tabela de verdade", "silogismo"], en: ["truth table", "syllogism"] },
  holds: ["Premises and conclusion"],
  neverFor: ["truth table,syllogism"],
  parts: [
    { id: "deck", standsFor: "Conclusion" },
    {
      id: "support",
      labelKey: "metaphor.bridge-argument.support.thing",
      standsFor: "Premises",
    },
  ],
  mapping: [
    {
      part: "deck",
      param: null,
    },
    {
      part: "support",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "False premises can lead to true conclusions.",
    },
    {
      id: "bound-2",
      text: "Inductive support admits degrees.",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "support", phases: [0, 0.41, 0.51, 0.69, 0.79, 1], shows: "support", sets: [], seconds: 3 }],
  params: {},
  calculate: (_v, _mode) => ({}),
  ...compose(
    (_state, _a, u) => {
      const give = pulse(u, 0.54, 1);
      return [
        p("deck", "bridge", 0, 0.44 + 0.6 * (1 - ramp(u, 0.25, 0.5)) - 0.31 * give, 0, 2.08, -0.2 * give),
        ...seq(2, (i) =>
          p(
            "support." + i,
            "block",
            i ? 1.45 : -1.45,
            -1.47 + 0.63 * stagger(i, 2, ramp(u, 0, 0.38)) - (i ? 0.72 * pulse(u, 0.48, 0.96) : 0),
            0,
            [0.38, 1.16, 0.83],
          ),
        ),
      ];
    },
    () => ({ yaw: -0.2, pitch: 0.27 }),
  ),
});
