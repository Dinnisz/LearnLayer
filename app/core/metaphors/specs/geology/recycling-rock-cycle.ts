import { pulse, stepTime } from "../../motion";
// Earle, Physical Geology 2e
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";

export default spec({
  id: "recycling-rock-cycle",
  version: 1,
  tier: "I",
  source: "Earle, Physical Geology 2e",
  titleKey: "metaphor.recycling-rock-cycle.title",
  areas: ["biologyGeology", "geology"],
  concepts: ["recycling-rock-cycle"],
  triggers: {
    pt: ["ciclo das rochas", "metamorfismo", "rochas magmáticas", "rochas sedimentares"],
    en: ["rock cycle", "metamorphism", "igneous rocks", "sedimentary rocks"],
  },
  antiTriggers: { pt: ["mineralogia"], en: ["mineralogy"] },
  holds: ["Rock cycle"],
  neverFor: ["mineralogy"],
  parts: [
    { id: "stone", labelKey: "metaphor.recycling-rock-cycle.stone.thing", standsFor: "Rock" },
    { id: "bins", labelKey: "metaphor.recycling-rock-cycle.bins.thing", standsFor: "Types" },
    { id: "route", labelKey: "metaphor.recycling-rock-cycle.route.thing", standsFor: "Changes" },
  ],
  mapping: [
    {
      thingKey: "metaphor.recycling-rock-cycle.stone.thing",
      conceptKey: "metaphor.recycling-rock-cycle.stone.concept",
      param: null,
    },
    {
      thingKey: "metaphor.recycling-rock-cycle.bins.thing",
      conceptKey: "metaphor.recycling-rock-cycle.bins.concept",
      param: null,
    },
    {
      thingKey: "metaphor.recycling-rock-cycle.route.thing",
      conceptKey: "metaphor.recycling-rock-cycle.route.concept",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Geological change can take millions of years.",
      cardKey: "metaphor.recycling-rock-cycle.breaks.bound-1.card",
    },
    {
      id: "bound-2",
      text: "Many pathways are possible.",
      cardKey: "metaphor.recycling-rock-cycle.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "cycle", shows: "cycle", sets: [], seconds: 3 }],
  params: {},
  calculate: (_v, _mode) => ({}),
  ...compose((_state, _a, u) => {
    return [
      p("route", "rim", 0, -0.37, 0, [1.87, 1.73, 1], [pi / 2, 0, 0]),
      ...seq(3, (i) =>
        p("bins." + i, "bucket", 1.87 * Math.cos((2 * pi * i) / 3), -0.37, 1.73 * Math.sin((2 * pi * i) / 3), 0.86),
      ),
      p(
        "stone",
        "block",
        1.87 * Math.cos(2 * pi * stepTime(u, 3)),
        0.55 + 0.41 * pulse((u * 3) % 1),
        1.73 * Math.sin(2 * pi * stepTime(u, 3)),
        0.47,
        u * pi,
      ),
    ];
  }),
});
