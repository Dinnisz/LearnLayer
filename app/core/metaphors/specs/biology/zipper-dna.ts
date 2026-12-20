import { stagger, ramp } from "../../motion";
// OpenStax Biology 2e
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "zipper-dna",
  version: 1,
  tier: "E",
  source: "OpenStax Biology 2e",
  titleKey: "metaphor.zipper-dna.title",
  areas: ["biologyGeology", "biology"],
  concepts: ["zipper-dna"],
  triggers: {
    pt: ["replicação", "complementaridade das bases", "cadeia complementar", "dna", "adn"],
    en: ["dna replication", "complementary strand", "dna"],
  },
  antiTriggers: { pt: ["tradução", "ribossomas"], en: ["translation", "ribosomes"] },
  holds: ["Complementary DNA strands"],
  neverFor: ["translation,ribosomes"],
  parts: [
    { id: "teeth", labelKey: "metaphor.zipper-dna.teeth.thing", standsFor: "Bases" },
    { id: "runner", labelKey: "metaphor.zipper-dna.runner.thing", standsFor: "Separation" },
    { id: "copy", labelKey: "metaphor.zipper-dna.copy.thing", standsFor: "Complement" },
  ],
  mapping: [
    { thingKey: "metaphor.zipper-dna.teeth.thing", conceptKey: "metaphor.zipper-dna.teeth.concept", param: null },
    { thingKey: "metaphor.zipper-dna.runner.thing", conceptKey: "metaphor.zipper-dna.runner.concept", param: null },
    { thingKey: "metaphor.zipper-dna.copy.thing", conceptKey: "metaphor.zipper-dna.copy.concept", param: null },
  ],
  breaks: [
    { id: "bound-1", text: "Strands have opposite directions.", cardKey: "metaphor.zipper-dna.breaks.bound-1.card" },
    {
      id: "bound-2",
      text: "Each new molecule keeps one original strand.",
      cardKey: "metaphor.zipper-dna.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "openStrands", shows: "open strands", sets: ["items"], seconds: 3 }],
  params: { items: param("count", "", "items", 6, 1, 8, false) },
  calculate: (_v, _mode) => ({}),
  ...compose((state, _a, u) => {
    const n = state.items?.length ?? 6;
    return [
      p("runner", "block", 0, 1.54 - u * 3.1, 0.22, 0.33),
      ...seq(n, (i) =>
        seq(2, (j) => {
          const y = 1.39 - (i * 2.77) / Math.max(1, n - 1),
            d = stagger(i, n, u, 0.76),
            x = (j ? 1 : -1) * (0.38 + d * 0.91);
          return [
            p("teeth." + i + "." + j, "block", x, y, 0, [0.51, 0.29, 0.45], 0, true, {
              label: j ? state.ops?.[i] : state.items?.[i],
            }),
            p("copy." + i + "." + j, "block", x + (j ? -0.69 : 0.69), y, 0, [0.48, 0.29, 0.45], 0, ramp(d, 0.57, 1), {
              look: "accentFaint",
            }),
          ];
        }).flat(),
      ).flat(),
    ];
  }),
});
