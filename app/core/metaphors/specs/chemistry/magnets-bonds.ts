import { ramp, pulse } from "../../motion";
// OpenStax Chemistry 2e §10
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "magnets-bonds",
  version: 1,
  tier: "I",
  source: "OpenStax Chemistry 2e §10",
  titleKey: "metaphor.magnets-bonds.title",
  areas: ["physicsChemistry", "chemistry"],
  concepts: ["magnets-bonds"],
  triggers: {
    pt: ["ligação iónica", "forças intermoleculares", "pontes de hidrogénio"],
    en: ["ionic bond", "intermolecular forces", "hydrogen bonds"],
  },
  antiTriggers: { pt: ["energia de ligação"], en: ["bond energy"] },
  holds: ["Ionic and intermolecular forces"],
  neverFor: ["bond energy"],
  parts: [
    { id: "lattice", labelKey: "metaphor.magnets-bonds.lattice.thing", standsFor: "Crystal" },
    { id: "weak", labelKey: "metaphor.magnets-bonds.weak.thing", standsFor: "Weak attraction" },
  ],
  mapping: [
    {
      thingKey: "metaphor.magnets-bonds.lattice.thing",
      conceptKey: "metaphor.magnets-bonds.lattice.concept",
      param: null,
    },
    { thingKey: "metaphor.magnets-bonds.weak.thing", conceptKey: "metaphor.magnets-bonds.weak.concept", param: null },
  ],
  breaks: [
    { id: "bound-1", text: "The forces are electric.", cardKey: "metaphor.magnets-bonds.breaks.bound-1.card" },
    {
      id: "bound-2",
      text: "Magnets do not model shared electrons.",
      cardKey: "metaphor.magnets-bonds.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "separate", shows: "separate", sets: [], seconds: 3 }],
  params: {},
  calculate: (_v, _mode) => ({}),
  ...compose((_state, _a, u) => {
    return [
      ...seq(18, (i) =>
        p(
          "lattice." + i,
          "sphere",
          -1.92 + (i % 3) * 0.65,
          (Math.floor(i / 3) % 3) * 0.65 - 0.65,
          Math.floor(i / 9) * 0.65,
          0.47,
        ),
      ),
      p("weak.cueEnergy", "arrow", 1.45, 0.42 + pulse(u, 0.58, 1), 0, 0.46, Math.PI / 2, pulse(u, 0.54, 1), {
        focused: true,
      }),
      ...seq(4, (i) =>
        p(
          "weak." + i,
          "block",
          1.45 +
            (0.34 + 0.62 * (0.23 * u ** 3 + 0.77 * ramp(u, 0.52, 0.71) + 0.12 * pulse(u, 0.64, 0.91))) *
              (i % 2 ? 1 : -1),
          Math.floor(i / 2) - 0.42,
          0,
          0.52,
        ),
      ),
    ];
  }),
});
