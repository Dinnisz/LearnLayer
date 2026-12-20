// OpenStax Biology 2e
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";

export default spec({
  id: "two-pumps-circulation",
  version: 1,
  tier: "I",
  source: "OpenStax Biology 2e",
  titleKey: "metaphor.two-pumps-circulation.title",
  areas: ["biologyGeology", "biology"],
  concepts: ["two-pumps-circulation"],
  triggers: {
    pt: ["dupla circulação", "circulação pulmonar", "circulação sistémica", "coração"],
    en: ["double circulation", "pulmonary circulation", "systemic circulation", "heart"],
  },
  antiTriggers: { pt: ["pressão arterial"], en: ["blood pressure"] },
  holds: ["Pulmonary and systemic circulation"],
  neverFor: ["blood pressure"],
  parts: [
    { id: "heart", labelKey: "metaphor.two-pumps-circulation.heart.thing", standsFor: "Heart" },
    { id: "lungs", labelKey: "metaphor.two-pumps-circulation.lungs.thing", standsFor: "Lungs" },
    { id: "body", labelKey: "metaphor.two-pumps-circulation.body.thing", standsFor: "Body" },
  ],
  mapping: [
    {
      thingKey: "metaphor.two-pumps-circulation.heart.thing",
      conceptKey: "metaphor.two-pumps-circulation.heart.concept",
      param: null,
    },
    {
      thingKey: "metaphor.two-pumps-circulation.lungs.thing",
      conceptKey: "metaphor.two-pumps-circulation.lungs.concept",
      param: null,
    },
    {
      thingKey: "metaphor.two-pumps-circulation.body.thing",
      conceptKey: "metaphor.two-pumps-circulation.body.concept",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Blood exchanges substances with tissues.",
      cardKey: "metaphor.two-pumps-circulation.breaks.bound-1.card",
    },
    { id: "bound-2", text: "Vessels are elastic.", cardKey: "metaphor.two-pumps-circulation.breaks.bound-2.card" },
  ],
  variants: ["standard"],
  actions: [{ id: "circulate", shows: "circulate", sets: [], seconds: 3 }],
  params: {},
  calculate: (_v, _mode) => ({}),
  ...compose((_state, _a, u) => {
    return [
      ...seq(2, (i) => p("heart." + i, "pump", i ? 0.38 : -0.38, 0, 0.24, 0.52, (i ? 1 : -1) * u * 6)),
      ...seq(2, (i) => [
        p(i ? "body" : "lungs", "rim", i ? 1.44 : -1.14, 0, 0, i ? 1.31 : 1.04),
        ...seq(11, (j) => {
          const t = 2 * pi * (j / 11 + u) * (i ? 1 : -1),
            r = i ? 1.31 : 1.04;
          return p(
            (i ? "body." : "lungs.") + j,
            "sphere",
            (i ? 1.44 : -1.14) + r * Math.cos(t),
            r * Math.sin(t),
            0,
            0.14,
            0,
            true,
            { focused: true },
          );
        }),
      ]).flat(),
    ];
  }),
});
