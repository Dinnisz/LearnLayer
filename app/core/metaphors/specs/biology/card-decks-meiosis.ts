import { stagger, ramp } from "../../motion";
// OpenStax Biology 2e
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "card-decks-meiosis",
  version: 1,
  tier: "E",

  areas: ["biologyGeology", "biology"],
  concepts: ["card-decks-meiosis"],
  triggers: {
    pt: [
      "meiose",
      "quadro de punnett",
      "cruzamento genético",
      "segregação dos alelos",
      "xadrez mendeliano",
      "heterozigóticos",
      "heterozigótico",
      "homozigótico",
      "alelos",
      "genótipo",
      "monoibridismo",
      "cruzamento",
    ],
    en: [
      "meiosis",
      "punnett square",
      "genetic cross",
      "allele segregation",
      "punnett",
      "heterozygous",
      "homozygous",
      "alleles",
      "genotype",
    ],
  },
  antiTriggers: { pt: ["genética de populações"], en: ["population genetics"] },
  holds: ["Mendelian inheritance"],
  neverFor: ["population genetics"],
  parts: [
    { id: "draw", standsFor: "Alleles" },
    { id: "decks", standsFor: "Parents" },
  ],
  mapping: [
    {
      part: "draw",
      param: null,
    },
    {
      part: "decks",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Linked genes may travel together.",
    },
    {
      id: "bound-2",
      text: "Crossing over exchanges segments.",
    },
    {
      id: "bound-3",
      text: "Dominance need not be complete.",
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
