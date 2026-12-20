import { stagger, pulse } from "../../motion";
// OpenStax Biology 2e
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";

export default spec({
  id: "sieve-osmosis",
  version: 1,
  tier: "I",
  source: "OpenStax Biology 2e",
  titleKey: "metaphor.sieve-osmosis.title",
  areas: ["biologyGeology", "biology"],
  concepts: ["sieve-osmosis"],
  triggers: {
    pt: ["osmose", "membrana semipermeável", "meio hipertónico"],
    en: ["osmosis", "semipermeable membrane", "hypertonic"],
  },
  antiTriggers: { pt: ["potencial hídrico"], en: ["water potential"] },
  holds: ["Osmosis"],
  neverFor: ["water potential"],
  parts: [
    { id: "water", labelKey: "metaphor.sieve-osmosis.water.thing", standsFor: "Water" },
    { id: "mesh", labelKey: "metaphor.sieve-osmosis.mesh.thing", standsFor: "Membrane" },
    { id: "solute", labelKey: "metaphor.sieve-osmosis.solute.thing", standsFor: "Solute" },
  ],
  mapping: [
    { thingKey: "metaphor.sieve-osmosis.water.thing", conceptKey: "metaphor.sieve-osmosis.water.concept", param: null },
    { thingKey: "metaphor.sieve-osmosis.mesh.thing", conceptKey: "metaphor.sieve-osmosis.mesh.concept", param: null },
    {
      thingKey: "metaphor.sieve-osmosis.solute.thing",
      conceptKey: "metaphor.sieve-osmosis.solute.concept",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Net movement favours the more concentrated side.",
      cardKey: "metaphor.sieve-osmosis.breaks.bound-1.card",
    },
    {
      id: "bound-2",
      text: "Membranes are selective beyond size.",
      cardKey: "metaphor.sieve-osmosis.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "diffuse", shows: "diffuse", sets: [], seconds: 3 }],
  params: {},
  calculate: (_v, _mode) => ({}),
  ...compose((_state, _a, u) => {
    return [
      p("mesh", "grid", 0, 0, 0, 1.21, [0, 0, pi / 2]),
      ...seq(2, (i) =>
        p("mesh.cup" + i, "block", i ? 1.09 : -1.09, 0, 0, [1.49, 1.84, 1.69], 0, true, { look: "faint" }),
      ),
      ...seq(9, (i) =>
        p(
          "water." + i,
          "sphere",
          -1.64 + 2.12 * stagger(i % 3, 3, u, 0.48) + (i % 3) * 0.51,
          Math.sin(i) * 0.56,
          Math.cos(i) * 0.66,
          0.19,
        ),
      ),
      ...seq(6, (i) =>
        p(
          "solute." + i,
          "sphere",
          0.62 - 0.29 * pulse(u, 0.11, 0.73) + (i % 3) * 0.55,
          -0.77,
          Math.floor(i / 3) * 0.64 - 0.37,
          0.35,
        ),
      ),
    ];
  }),
});
