import { ramp, pulse } from "../../motion";
// OpenStax Biology 2e
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "security-immune",
  version: 1,
  tier: "I",

  areas: ["biologyGeology", "biology"],
  concepts: ["security-immune"],
  triggers: {
    pt: [
      "memória imunitária",
      "imunidade",
      "linfócitos",
      "anticorpos",
      "vacinação",
      "vacina",
      "células de memória",
      "sistema imunitário",
      "antigénio",
      "agente patogénico",
      "imunidade adquirida",
    ],
    en: [
      "immune memory",
      "immunity",
      "lymphocytes",
      "antibodies",
      "vaccination",
      "vaccine",
      "memory cells",
      "antigen",
      "immune",
    ],
  },
  antiTriggers: { pt: ["mecanismo molecular"], en: ["molecular mechanism"] },
  holds: ["Immune memory"],
  neverFor: ["molecular mechanism"],
  parts: [
    { id: "guards", standsFor: "Lymphocytes" },
    { id: "entry", standsFor: "Barrier" },
    { id: "badge", standsFor: "Memory" },
  ],
  mapping: [
    {
      part: "guards",
      param: null,
    },
    {
      part: "entry",
      param: null,
    },
    {
      part: "badge",
      param: null,
    },
  ],
  breaks: [
    { id: "bound-1", text: "Lymphocytes are selected." },
    {
      id: "bound-2",
      text: "Immune responses may target the body.",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "recognize", shows: "recognize", sets: [], seconds: 3 }],
  params: {},
  calculate: (_v, _mode) => ({}),
  ...compose((_state, _a, u) => {
    return [
      p("entry", "door", 0.27, 0.14, -0.85, 1.68),
      ...seq(2, (i) =>
        p(
          "guards." + i,
          "person",
          i ? 1.69 + 0.84 * (1 - ramp(u, 0.55, 0.93)) : -1.43,
          0.04,
          0.16,
          1.51,
          0,
          i ? ramp(u, 0.48, 0.79) : 1,
          { pose: "point" },
        ),
      ),
      p("badge", "card", -0.92 + 0.71 * ramp(u, 0.03, 0.43), 0.41, 0.81, 0.56, [0, 1.05 * pulse(u, 0.23, 0.7), 0]),
    ];
  }),
});
