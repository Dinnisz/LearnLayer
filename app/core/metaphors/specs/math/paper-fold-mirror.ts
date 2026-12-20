import { ramp } from "../../motion";
// OpenStax Precalculus 2e, Introductory Statistics
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";
import { pi } from "../../sceneKit";

export default spec({
  id: "paper-fold-mirror",
  version: 1,
  tier: "I",
  source: "OpenStax Precalculus 2e, Introductory Statistics",
  titleKey: "metaphor.paper-fold-mirror.title",
  areas: ["math"],
  concepts: ["paper-fold-mirror"],
  triggers: {
    pt: ["simetria axial", "função par", "função ímpar", "reflexão no eixo"],
    en: ["reflection symmetry", "even function", "odd function"],
  },
  antiTriggers: { pt: ["translação", "homotetia"], en: ["translation", "dilation"] },
  holds: ["Reflection symmetry"],
  neverFor: ["translation,dilation"],
  parts: [
    { id: "paper", labelKey: "metaphor.paper-fold-mirror.paper.thing", standsFor: "Plane" },
    { id: "ink", labelKey: "metaphor.paper-fold-mirror.ink.thing", standsFor: "Image" },
    { id: "fold", labelKey: "metaphor.paper-fold-mirror.fold.thing", standsFor: "Axis" },
  ],
  mapping: [
    {
      thingKey: "metaphor.paper-fold-mirror.paper.thing",
      conceptKey: "metaphor.paper-fold-mirror.paper.concept",
      param: null,
    },
    {
      thingKey: "metaphor.paper-fold-mirror.ink.thing",
      conceptKey: "metaphor.paper-fold-mirror.ink.concept",
      param: null,
    },
    {
      thingKey: "metaphor.paper-fold-mirror.fold.thing",
      conceptKey: "metaphor.paper-fold-mirror.fold.concept",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "An inverse is a function only for injective maps.",
      cardKey: "metaphor.paper-fold-mirror.breaks.bound-1.card",
    },
    { id: "bound-2", text: "Axes require the same scale.", cardKey: "metaphor.paper-fold-mirror.breaks.bound-2.card" },
  ],
  variants: ["standard"],
  actions: [{ id: "unfold", shows: "unfold", sets: [], seconds: 3 }],
  params: {},
  calculate: (_v, _mode) => ({}),
  ...compose((_state, _a, u) => {
    return [
      p("paper", "block", -1, 0, 0, [1.48, 2.4, 0.046]),
      p("paper.flap", "block", -Math.cos(pi * u), 0, Math.sin(pi * u), [1.48, 2.4, 0.046], [0, pi * (1 - u), 0]),
      p("fold", "block", 0, 0, 0.07, [0.036, 2.59, 0.04]),
      p("ink", "sphere", -1.43, 0.44, 0.12, [0.42, 0.63, 0.1]),
      p("ink.copy", "sphere", 1.43, 0.44, 0.12, [0.42, 0.63, 0.1], 0, ramp(u, 0.5, 0.87)),
    ];
  }),
});
