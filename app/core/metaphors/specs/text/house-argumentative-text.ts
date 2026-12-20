import { ramp } from "../../motion";
// OpenStax Writing Guide / IAVE Português e História
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "house-argumentative-text",
  version: 1,
  tier: "I",
  source: "OpenStax Writing Guide / IAVE Português e História",
  titleKey: "metaphor.house-argumentative-text.title",
  areas: ["reading", "text"],
  concepts: ["house-argumentative-text"],
  triggers: {
    pt: ["texto argumentativo", "texto expositivo", "tese e argumentos"],
    en: ["argumentative text", "expository text", "essay structure"],
  },
  antiTriggers: { pt: ["poesia"], en: ["poetry"] },
  holds: ["Argumentative text structure"],
  neverFor: ["poetry"],
  parts: [
    { id: "roof", labelKey: "metaphor.house-argumentative-text.roof.thing", standsFor: "Conclusion" },
    { id: "base", labelKey: "metaphor.house-argumentative-text.base.thing", standsFor: "Thesis" },
    { id: "walls", labelKey: "metaphor.house-argumentative-text.walls.thing", standsFor: "Arguments" },
    { id: "window", labelKey: "metaphor.house-argumentative-text.window.thing", standsFor: "Example" },
  ],
  mapping: [
    {
      thingKey: "metaphor.house-argumentative-text.roof.thing",
      conceptKey: "metaphor.house-argumentative-text.roof.concept",
      param: null,
    },
    {
      thingKey: "metaphor.house-argumentative-text.base.thing",
      conceptKey: "metaphor.house-argumentative-text.base.concept",
      param: null,
    },
    {
      thingKey: "metaphor.house-argumentative-text.walls.thing",
      conceptKey: "metaphor.house-argumentative-text.walls.concept",
      param: null,
    },
    {
      thingKey: "metaphor.house-argumentative-text.window.thing",
      conceptKey: "metaphor.house-argumentative-text.window.concept",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Other structures can work.",
      cardKey: "metaphor.house-argumentative-text.breaks.bound-1.card",
    },
    {
      id: "bound-2",
      text: "Emotion also persuades.",
      cardKey: "metaphor.house-argumentative-text.breaks.bound-2.card",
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
