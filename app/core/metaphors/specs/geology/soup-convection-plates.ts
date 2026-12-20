import { ramp } from "../../motion";
// Earle, Physical Geology 2e
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "soup-convection-plates",
  version: 1,
  tier: "I",
  source: "Earle, Physical Geology 2e",
  titleKey: "metaphor.soup-convection-plates.title",
  areas: ["biologyGeology", "geology"],
  concepts: ["soup-convection-plates"],
  triggers: {
    pt: ["placas tectónicas", "tectónica de placas", "manto", "convecção", "limite construtivo"],
    en: ["plate tectonics", "tectonic plates", "mantle", "convection"],
  },
  antiTriggers: { pt: ["sismologia"], en: ["seismology"] },
  holds: ["Plate tectonics"],
  neverFor: ["seismology"],
  parts: [
    { id: "plates", labelKey: "metaphor.soup-convection-plates.plates.thing", standsFor: "Plates" },
    { id: "pan", labelKey: "metaphor.soup-convection-plates.pan.thing", standsFor: "Mantle" },
    { id: "current", labelKey: "metaphor.soup-convection-plates.current.thing", standsFor: "Convection" },
  ],
  mapping: [
    {
      thingKey: "metaphor.soup-convection-plates.plates.thing",
      conceptKey: "metaphor.soup-convection-plates.plates.concept",
      param: null,
    },
    {
      thingKey: "metaphor.soup-convection-plates.pan.thing",
      conceptKey: "metaphor.soup-convection-plates.pan.concept",
      param: null,
    },
    {
      thingKey: "metaphor.soup-convection-plates.current.thing",
      conceptKey: "metaphor.soup-convection-plates.current.concept",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Mantle rock is solid over short times.",
      cardKey: "metaphor.soup-convection-plates.breaks.bound-1.card",
    },
    {
      id: "bound-2",
      text: "Sinking slabs also pull plates.",
      cardKey: "metaphor.soup-convection-plates.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "spread", shows: "spread", sets: [], seconds: 3 }],
  params: {},
  calculate: (_v, _mode) => ({}),
  ...compose((_state, _a, u) => {
    return [
      p("pan", "bucket", 0, -0.51, 0, [2.63, 1.12, 2.38]),
      ...seq(2, (i) =>
        p("plates." + i, "block", (i ? 1 : -1) * (0.52 + 0.56 * ramp(u, 0.21, 0.94)), 0.47, 0, [0.73, 0.19, 1.31]),
      ),
      ...seq(2, (i) =>
        p(
          "current." + i,
          "curved",
          (i ? 0.79 : -0.79) * (_a ? ramp(u, 0.05, 0.64) : 1),
          -0.56 - 0.49 * (_a ? 1 - ramp(u, 0, 0.39) : 0),
          0.54,
          0.73,
          (i ? 1 : -1) * u * 6,
        ),
      ),
    ];
  }),
});
