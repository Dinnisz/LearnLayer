import { ramp, pulse } from "../../motion";
// OpenStax Biology 2e
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";

export default spec({
  id: "lock-key-enzyme",
  version: 1,
  tier: "I",

  areas: ["biologyGeology", "biology"],
  concepts: ["lock-key-enzyme"],
  triggers: {
    pt: ["enzima", "enzimas", "substrato", "centro ativo", "inibição competitiva"],
    en: ["enzyme", "substrate", "active site", "competitive inhibition"],
  },
  antiTriggers: { pt: ["michaelis menten"], en: ["michaelis menten"] },
  holds: ["Enzyme specificity"],
  neverFor: ["michaelis menten"],
  parts: [
    { id: "key", standsFor: "Substrate" },
    { id: "lock", standsFor: "Enzyme" },
  ],
  mapping: [
    { part: "key", param: null },
    {
      part: "lock",
      param: null,
    },
  ],
  breaks: [
    { id: "bound-1", text: "Induced fit changes shape." },
    {
      id: "bound-2",
      text: "Temperature and pH affect structure.",
    },
  ],
  variants: ["fit", "blocked"],
  actions: [
    {
      id: "fit",
      phases: [0, 0.42, 0.56, 0.72, 1],
      camera: { focus: "key", dolly: 0.085, orbit: 5 },
      shows: "fit",
      sets: [],
      seconds: 3,
    },
  ],
  params: {},
  calculate: (_v, _mode) => ({}),
  ...compose((state, _a, u) => {
    const mode = state.variant;
    return [
      p("lock", "lock", 0.82, 0.31, 0, 1.71),
      p("key", "key", -2.06 + ramp(u, 0, 0.55) * (mode === "blocked" ? 1.43 : 2.08), -0.07, 0.82, 0.97, [
        mode === "fit" ? 1.25 * pulse(u, 0.39, 0.86) : 0,
        0,
        0,
      ]),
      p(
        "lock.cueProduct",
        "sphere",
        0.9 + 1.54 * ramp(u, 0.58, 1),
        0.29,
        0.91,
        0.39,
        0,
        mode === "fit" ? pulse(u, 0.55, 1) : 0,
        { focused: true },
      ),
    ];
  }),
});
