import { pulse, stepTime } from "../../motion";
// Earle, Physical Geology 2e
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";

export default spec({
  id: "recycling-rock-cycle",
  version: 1,
  tier: "I",

  areas: ["biologyGeology", "geology"],
  concepts: ["recycling-rock-cycle"],
  triggers: {
    pt: [
      "ciclo das rochas",
      "metamorfismo",
      "rochas magmáticas",
      "rochas sedimentares",
      "rocha magmática",
      "rocha sedimentar",
      "rocha metamórfica",
      "diagénese",
      "meteorização",
      "ciclo litológico",
    ],
    en: ["rock cycle", "metamorphism", "igneous rocks", "sedimentary rocks", "igneous", "sedimentary", "metamorphic"],
  },
  antiTriggers: { pt: ["mineralogia"], en: ["mineralogy"] },
  holds: ["Rock cycle"],
  neverFor: ["mineralogy"],
  parts: [
    { id: "stone", standsFor: "Rock" },
    { id: "bins", standsFor: "Types" },
    { id: "route", standsFor: "Changes" },
  ],
  mapping: [
    {
      part: "stone",
      param: null,
    },
    {
      part: "bins",
      param: null,
    },
    {
      part: "route",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Geological change can take millions of years.",
    },
    {
      id: "bound-2",
      text: "Many pathways are possible.",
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
