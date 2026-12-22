import { stagger, pulse, easeInOut, phase } from "../../motion";
// OpenStax Chemistry 2e §4
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "sandwich-limiting",
  version: 1,
  tier: "Q",

  areas: ["physicsChemistry", "chemistry"],
  concepts: ["sandwich-limiting"],
  triggers: {
    pt: [
      "reagente limitante",
      "estequiometria",
      "rendimento teórico",
      "reagente em excesso",
      "limitante",
      "excesso",
      "proporções estequiométricas",
      "esgota primeiro",
      "reagente se esgota",
    ],
    en: [
      "limiting reactant",
      "stoichiometry",
      "theoretical yield",
      "limiting reagent",
      "excess reactant",
      "runs out first",
    ],
  },
  antiTriggers: { pt: ["equilíbrio químico"], en: ["chemical equilibrium"] },
  holds: ["Limiting reactant"],
  neverFor: ["chemical equilibrium"],
  parts: [
    { id: "bread", standsFor: "Reactant A" },
    { id: "filling", standsFor: "Reactant B" },
    { id: "bench", standsFor: "Maximum yield" },
  ],
  mapping: [
    {
      part: "bread",
      param: "A",
    },
    {
      part: "filling",
      param: "B",
    },
    {
      part: "bench",
      param: "product",
    },
  ],
  breaks: [
    { id: "bound-1", text: "Real yield can be lower." },
    {
      id: "bound-2",
      text: "Ratios refer to moles not mass.",
    },
  ],
  variants: ["standard"],
  actions: [
    { id: "assemble", shows: "assemble", sets: ["A", "B", "a", "b"], seconds: 3 },
    // The step that teaches: what is left over is the reagent in excess, set apart from the finished sandwiches.
    { id: "leftover", shows: "set the leftover apart", sets: [], seconds: 2.5 },
  ],
  params: {
    A: param("dimensionless", "mol", "n1", 6, 0, 1e30, false),
    B: param("dimensionless", "mol", "n2", 2, 0, 1e30, false),
    a: param("count", "", "a", 2, 1, 1e30, false),
    b: param("count", "", "b", 1, 1, 1e30, false),
    product: param("dimensionless", "mol", "n", 0, 0, 1e30, true),
    excessA: param("dimensionless", "mol", "excessA", 0, 0, 1e30, true),
    excessB: param("dimensionless", "mol", "excessB", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => {
    const product = Math.min(v.A / v.a, v.B / v.b);
    return { product, excessA: v.A - product * v.a, excessB: v.B - product * v.b };
  },
  ...compose((state, action, u) => {
    const apart = action === "leftover";
    const layer = (i: number) => (apart ? 1 : stagger((i % 2) * 3 + (i > 1 ? 2 : 0), 6, u, 0.75)),
      fill = (i: number) => (apart ? 1 : stagger(3 * i + 1, 6, u, 0.75));
    const aside = apart ? easeInOut(phase(u, 0.12, 0.72)) : 0;
    return [
      p("bench", "table", 0, -1, 0, [2.67, 1.41, 1.62]),
      ...seq(6, (i) =>
        p(
          "bread." + i,
          "block",
          i >= 4 ? -1.61 + 0.35 * aside : ((i % 2) * 1.35 - 0.32) * layer(i) - 1.6 * (1 - layer(i)),
          0.15 * (i % 2) -
            0.27 +
            (i < 4 ? (i > 1 ? 0.37 : 0) : 0) +
            (i < 4 ? 0.72 * pulse(layer(i)) : 0.3 * pulse(aside)),
          i >= 4 ? 0.62 * aside : 0,
          [0.84 + (i >= 4 && state.values.excessA ? 0.18 * pulse(u, 0.8, 1) : 0), 0.12, 0.87],
        ),
      ),
      ...seq(2, (i) =>
        p(
          "filling." + i,
          "block",
          1.82 * (1 - fill(i)) + (i * 1.35 - 0.32) * fill(i),
          -0.09 + 0.75 * pulse(fill(i)),
          0,
          [0.86, 0.08, 0.91],
        ),
      ),
    ];
  }),
});
