import { stagger, ramp } from "../../motion";
// OpenStax Biology 2e
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "card-decks-meiosis",
  version: 1,
  tier: "E",
  source: "OpenStax Biology 2e",
  titleKey: "metaphor.card-decks-meiosis.title",
  areas: ["biologyGeology", "biology"],
  concepts: ["card-decks-meiosis"],
  triggers: {
    pt: ["meiose", "quadro de punnett", "cruzamento genético", "segregação dos alelos"],
    en: ["meiosis", "punnett square", "genetic cross", "allele segregation"],
  },
  antiTriggers: { pt: ["genética de populações"], en: ["population genetics"] },
  holds: ["Mendelian inheritance"],
  neverFor: ["population genetics"],
  parts: [
    { id: "draw", labelKey: "metaphor.card-decks-meiosis.draw.thing", standsFor: "Alleles" },
    { id: "decks", labelKey: "metaphor.card-decks-meiosis.decks.thing", standsFor: "Parents" },
  ],
  mapping: [
    {
      thingKey: "metaphor.card-decks-meiosis.draw.thing",
      conceptKey: "metaphor.card-decks-meiosis.draw.concept",
      param: null,
    },
    {
      thingKey: "metaphor.card-decks-meiosis.decks.thing",
      conceptKey: "metaphor.card-decks-meiosis.decks.concept",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Linked genes may travel together.",
      cardKey: "metaphor.card-decks-meiosis.breaks.bound-1.card",
    },
    {
      id: "bound-2",
      text: "Crossing over exchanges segments.",
      cardKey: "metaphor.card-decks-meiosis.breaks.bound-2.card",
    },
    {
      id: "bound-3",
      text: "Dominance need not be complete.",
      cardKey: "metaphor.card-decks-meiosis.breaks.bound-3.card",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "deal", phases: [0, 0.32, 0.53, 0.8, 1], shows: "deal", sets: ["items"], seconds: 3 }],
  params: { items: param("count", "", "items", 2, 2, 2, false) },
  calculate: (_v, _mode) => ({}),
  ...compose((state, _a, u) => {
    return [
      ...seq(2, (i) => p("decks." + i, "card", i ? 1.81 : -1.81, 0, -0.25, 1.32)),
      ...seq(4, (i) =>
        p(
          "draw." + i,
          "card",
          (i % 2 ? 1 : -1) * (1.72 - ramp(u, 0.18, 0.55) * 1.27),
          (i < 2 ? 0.61 : -0.61) * (_a ? ramp(u, 0.48, 0.89) : 1),
          0.71,
          0.67,
          0,
          stagger(i % 2, 2, ramp(u, 0, 0.24)),
          {
            label: state.ops?.[i],
          },
        ),
      ),
    ];
  }),
});
