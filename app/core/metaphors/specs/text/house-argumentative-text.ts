import { ramp } from "../../motion";
// OpenStax Writing Guide / IAVE Português e História
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "house-argumentative-text",
  version: 1,
  tier: "I",

  areas: ["reading", "text"],
  concepts: ["house-argumentative-text"],
  triggers: {
    pt: [
      "texto argumentativo",
      "texto expositivo",
      "tese e argumentos",
      "tese",
      "texto de opinião",
      "argumentos e a conclusão",
      "estrutura do texto",
      "introdução desenvolvimento e conclusão",
      "apreciação crítica",
    ],
    en: ["argumentative text", "expository text", "essay structure", "thesis", "argumentative essay", "opinion essay"],
  },
  antiTriggers: { pt: ["poesia"], en: ["poetry"] },
  holds: ["Argumentative text structure"],
  neverFor: ["poetry"],
  parts: [
    { id: "roof", standsFor: "Conclusion" },
    { id: "base", standsFor: "Thesis" },
    { id: "walls", standsFor: "Arguments" },
    { id: "window", standsFor: "Example" },
  ],
  mapping: [
    {
      part: "roof",
      param: null,
    },
    {
      part: "base",
      param: null,
    },
    {
      part: "walls",
      param: null,
    },
    {
      part: "window",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Other structures can work.",
    },
    {
      id: "bound-2",
      text: "Emotion also persuades.",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "build", phases: [0, 0.31, 0.52, 0.73, 1], shows: "build", sets: [], seconds: 3 }],
  params: {},
  calculate: (_v, _mode) => ({}),
  ...compose((_state, _a, u) => {
    return [
      p("base", "block", 0, -1.03, 0, [2.62, 0.26, 1.82], 0, ramp(u, 0, 0.25)),
      p("walls", "room", 0, -0.06, 0, 1.64, 0, ramp(u, 0.19, 0.52)),
      p("window", "card", 0.43, 0.11, -1.15, 0.84, 0, ramp(u, 0.42, 0.71)),
      ...seq(2, (i) =>
        p(
          "roof." + i,
          "block",
          i ? 0.91 : -0.91,
          1.87 - ramp(u, 0.6, 1) * 0.58,
          0,
          [1.58, 0.16, 2.32],
          i ? -0.59 : 0.59,
          ramp(u, 0.55, 0.78),
        ),
      ),
    ];
  }),
});
