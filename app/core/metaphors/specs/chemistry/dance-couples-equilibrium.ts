import { ramp } from "../../motion";
// OpenStax Chemistry 2e §13
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";
import { Params } from "../../../illustrations/animated/figureCanvas";
import { equilibrium } from "../../../illustrations/animated/chemistry";
export default spec({
  id: "dance-couples-equilibrium",
  version: 1,
  tier: "Q",

  areas: ["physicsChemistry", "chemistry"],
  concepts: ["dance-couples-equilibrium"],
  triggers: {
    pt: [
      "equilíbrio químico",
      "le chatelier",
      "kc",
      "tabela ice",
      "equilíbrio dinâmico",
      "constante de equilíbrio",
      "reação inversa",
      "estado de equilíbrio",
      "sistema em equilíbrio",
    ],
    en: [
      "chemical equilibrium",
      "le chatelier",
      "ice table",
      "dynamic equilibrium",
      "equilibrium constant",
      "reverse reaction",
    ],
  },
  antiTriggers: { pt: ["ordem da reação"], en: ["reaction order"] },
  holds: ["Dynamic equilibrium"],
  neverFor: ["reaction order"],
  parts: [
    { id: "pairs", standsFor: "Product" },
    { id: "solo", standsFor: "Reactants" },
    { id: "floor", standsFor: "Constant" },
  ],
  mapping: [
    {
      part: "pairs",
      param: "product",
    },
    {
      part: "solo",
      param: null,
    },
    {
      part: "floor",
      param: "K",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Molecules do not choose partners.",
    },
    {
      id: "bound-2",
      text: "Only temperature changes K.",
    },
    {
      id: "bound-3",
      text: "Rates depend on collisions and energy.",
    },
  ],
  variants: ["standard"],
  actions: [
    { id: "exchange", shows: "exchange", sets: ["A", "B", "K"], seconds: 3 },
    {
      id: "addReactant",
      phases: [0, 0.4, 1],
      shows: "add more of one reactant: new pairs form until the balance returns",
      sets: [],
      seconds: 3.5,
    },
  ],
  params: {
    A: param("dimensionless", "mol/L", "A", 1, 0, 1e30, false),
    B: param("dimensionless", "mol/L", "B", 1, 0, 1e30, false),
    K: param("dimensionless", "L/mol", "Kc", 4, 1e-6, 1e6, false),
    product: param("dimensionless", "mol/L", "C", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => {
    const system = equilibrium(
      new Params({
        type: "iceTable",
        params: {
          reactants: [
            { name: "A", c0: v.A },
            { name: "B", c0: v.B },
          ],
          products: [{ name: "AB", c0: 0 }],
          K: v.K,
        },
      }),
    );
    return { product: system?.extent ?? NaN };
  },
  ...compose((_state, action, raw) => {
    // addReactant: two dancers walk in on the reactant side, then one of them pairs up with a waiting dancer.
    const adding = action === "addReactant",
      u = adding ? 1 : raw,
      walk = ramp(raw, 0, 0.4),
      pair = ramp(raw, 0.45, 0.95);
    const x = 0.32 + 0.32 * Math.cos(3 * pi * u);
    return [
      ...seq(2, (i) =>
        p(
          "solo.cueNew" + i,
          "person",
          3.4 - 1.25 * walk - (i ? 0.62 : 0) - (i ? 0 : 1.9 * pair),
          0,
          0.75 + (i ? 0.62 : 0) - (i ? 0 : 1.5 * pair),
          0.91,
          [0, -pi / 2, 0],
          adding ? ramp(raw, 0, 0.12) : 0,
          { pose: i || pair < 1 ? "walk" : "point" },
        ),
      ),
      p("floor", "block", 0, -0.8, 0, [3.95, 0.11, 2.52]),
      ...seq(4, (i) =>
        p(
          "pairs." + i,
          "person",
          (i < 2 ? -1 : 1) * (1.12 + (i % 2 ? 1 : -1) * (0.33 + x)),
          0,
          -0.75,
          0.91,
          [0, i * pi, 0],
          true,
          { pose: "point" },
        ),
      ),
      ...seq(4, (i) =>
        p(
          "solo." + i,
          "person",
          (i < 2 ? -1 : 1) * (1.12 + (i % 2 ? 1 : -1) * (0.97 - (0.32 + 0.32 * Math.cos(3 * pi * ramp(u, 0.045, 1))))),
          0,
          0.75,
          0.91,
          [0, i * pi, 0],
          true,
          { pose: "walk" },
        ),
      ),
    ];
  }),
});
