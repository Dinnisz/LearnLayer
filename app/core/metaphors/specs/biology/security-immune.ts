import { ramp, pulse } from "../../motion";
// OpenStax Biology 2e
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "security-immune",
  version: 1,
  tier: "I",
  source: "OpenStax Biology 2e",
  titleKey: "metaphor.security-immune.title",
  areas: ["biologyGeology", "biology"],
  concepts: ["security-immune"],
  triggers: {
    pt: ["memória imunitária", "imunidade", "linfócitos", "anticorpos"],
    en: ["immune memory", "immunity", "lymphocytes", "antibodies"],
  },
  antiTriggers: { pt: ["mecanismo molecular"], en: ["molecular mechanism"] },
  holds: ["Immune memory"],
  neverFor: ["molecular mechanism"],
  parts: [
    { id: "guards", labelKey: "metaphor.security-immune.guards.thing", standsFor: "Lymphocytes" },
    { id: "entry", labelKey: "metaphor.security-immune.entry.thing", standsFor: "Barrier" },
    { id: "badge", labelKey: "metaphor.security-immune.badge.thing", standsFor: "Memory" },
  ],
  mapping: [
    {
      thingKey: "metaphor.security-immune.guards.thing",
      conceptKey: "metaphor.security-immune.guards.concept",
      param: null,
    },
    {
      thingKey: "metaphor.security-immune.entry.thing",
      conceptKey: "metaphor.security-immune.entry.concept",
      param: null,
    },
    {
      thingKey: "metaphor.security-immune.badge.thing",
      conceptKey: "metaphor.security-immune.badge.concept",
      param: null,
    },
  ],
  breaks: [
    { id: "bound-1", text: "Lymphocytes are selected.", cardKey: "metaphor.security-immune.breaks.bound-1.card" },
    {
      id: "bound-2",
      text: "Immune responses may target the body.",
      cardKey: "metaphor.security-immune.breaks.bound-2.card",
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
