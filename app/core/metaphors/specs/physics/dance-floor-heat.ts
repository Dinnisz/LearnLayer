// OpenStax UP2 §1
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "dance-floor-heat",
  version: 1,
  tier: "I",
  source: "OpenStax UP2 §1",
  titleKey: "metaphor.dance-floor-heat.title",
  areas: ["physicsChemistry", "physics"],
  concepts: ["dance-floor-heat"],
  triggers: {
    pt: ["agitação térmica", "condução térmica", "dilatação térmica"],
    en: ["thermal agitation", "heat conduction", "thermal expansion"],
  },
  antiTriggers: { pt: ["radiação térmica"], en: ["thermal radiation"] },
  holds: ["Thermal agitation"],
  neverFor: ["thermal radiation"],
  parts: [
    { id: "crowd", labelKey: "metaphor.dance-floor-heat.crowd.thing", standsFor: "Particles" },
    { id: "floor", labelKey: "metaphor.dance-floor-heat.floor.thing", standsFor: "Volume" },
  ],
  mapping: [
    {
      thingKey: "metaphor.dance-floor-heat.crowd.thing",
      conceptKey: "metaphor.dance-floor-heat.crowd.concept",
      param: null,
    },
    {
      thingKey: "metaphor.dance-floor-heat.floor.thing",
      conceptKey: "metaphor.dance-floor-heat.floor.concept",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Exact proportionality only in an ideal gas.",
      cardKey: "metaphor.dance-floor-heat.breaks.bound-1.card",
    },
    { id: "bound-2", text: "Particles make no choices.", cardKey: "metaphor.dance-floor-heat.breaks.bound-2.card" },
    { id: "bound-3", text: "Heat is not a substance.", cardKey: "metaphor.dance-floor-heat.breaks.bound-3.card" },
  ],
  variants: ["standard"],
  actions: [{ id: "heat", shows: "heat", sets: [], seconds: 3 }],
  params: {},
  calculate: (_v, _mode) => ({}),
  ...compose((_state, _a, u) => {
    return [
      ...seq(12, (i) =>
        p(
          "crowd." + i,
          "person",
          ((i % 4) - 1.5) * (1 + 0.23 * u),
          0.22 * u * Math.sin(i + u * (10 + 16 * u)),
          Math.floor(i / 4) - 1,
          0.68,
          [0, i + 3 * u, 0],
          true,
          { pose: "walk" },
        ),
      ),
      p("floor", "block", 0, -0.78, 0, [3.4 + u, 0.09, 2.72]),
    ];
  }),
});
