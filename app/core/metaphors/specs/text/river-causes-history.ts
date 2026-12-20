// OpenStax Writing Guide / IAVE Português e História
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "river-causes-history",
  version: 1,
  tier: "I",
  source: "OpenStax Writing Guide / IAVE Português e História",
  titleKey: "metaphor.river-causes-history.title",
  areas: ["reading", "text"],
  concepts: ["river-causes-history"],
  triggers: {
    pt: ["causas e consequências", "multicausalidade", "causas da", "causas do"],
    en: ["causes and consequences", "multiple causes", "causes of"],
  },
  antiTriggers: { pt: ["cronologia"], en: ["chronology"] },
  holds: ["Multiple historical causes"],
  neverFor: ["chronology"],
  parts: [
    { id: "tributary", labelKey: "metaphor.river-causes-history.tributary.thing", standsFor: "Causes" },
    { id: "river", labelKey: "metaphor.river-causes-history.river.thing", standsFor: "Event" },
    { id: "delta", labelKey: "metaphor.river-causes-history.delta.thing", standsFor: "Consequences" },
  ],
  mapping: [
    {
      thingKey: "metaphor.river-causes-history.tributary.thing",
      conceptKey: "metaphor.river-causes-history.tributary.concept",
      param: null,
    },
    {
      thingKey: "metaphor.river-causes-history.river.thing",
      conceptKey: "metaphor.river-causes-history.river.concept",
      param: null,
    },
    {
      thingKey: "metaphor.river-causes-history.delta.thing",
      conceptKey: "metaphor.river-causes-history.delta.concept",
      param: null,
    },
  ],
  breaks: [
    { id: "bound-1", text: "People make choices.", cardKey: "metaphor.river-causes-history.breaks.bound-1.card" },
    {
      id: "bound-2",
      text: "Effects can feed back into causes.",
      cardKey: "metaphor.river-causes-history.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "merge", shows: "merge", sets: [], seconds: 3 }],
  params: {},
  calculate: (_v, _mode) => ({}),
  ...compose((_state, _a, u) => {
    return [
      p("river", "block", 0, 0, 0, [1.67, 0.42, 0.3]),
      ...seq(4, (i) =>
        p(
          (i < 2 ? "tributary." : "delta.") + i,
          "block",
          i < 2 ? -1.85 : 1.85,
          i % 2 ? 0.54 : -0.54,
          0,
          [1.44, 0.17, 0.22],
          (i < 2 ? 1 : -1) * (i % 2 ? -0.58 : 0.58),
        ),
      ),
      p("river.flow", "sphere", 4 * u - 2, 0, 0.19, 0.19, 0, true, { focused: true }),
    ];
  }),
});
