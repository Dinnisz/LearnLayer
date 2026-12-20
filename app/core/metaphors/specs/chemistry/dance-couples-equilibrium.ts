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
  source: "OpenStax Chemistry 2e §13",
  titleKey: "metaphor.dance-couples-equilibrium.title",
  areas: ["physicsChemistry", "chemistry"],
  concepts: ["dance-couples-equilibrium"],
  triggers: {
    pt: ["equilíbrio químico", "le chatelier", "kc", "tabela ice"],
    en: ["chemical equilibrium", "le chatelier", "ice table"],
  },
  antiTriggers: { pt: ["ordem da reação"], en: ["reaction order"] },
  holds: ["Dynamic equilibrium"],
  neverFor: ["reaction order"],
  parts: [
    { id: "pairs", labelKey: "metaphor.dance-couples-equilibrium.pairs.thing", standsFor: "Product" },
    { id: "solo", labelKey: "metaphor.dance-couples-equilibrium.solo.thing", standsFor: "Reactants" },
    { id: "floor", labelKey: "metaphor.dance-couples-equilibrium.floor.thing", standsFor: "Constant" },
  ],
  mapping: [
    {
      thingKey: "metaphor.dance-couples-equilibrium.pairs.thing",
      conceptKey: "metaphor.dance-couples-equilibrium.pairs.concept",
      param: "product",
    },
    {
      thingKey: "metaphor.dance-couples-equilibrium.solo.thing",
      conceptKey: "metaphor.dance-couples-equilibrium.solo.concept",
      param: null,
    },
    {
      thingKey: "metaphor.dance-couples-equilibrium.floor.thing",
      conceptKey: "metaphor.dance-couples-equilibrium.floor.concept",
      param: "K",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Molecules do not choose partners.",
      cardKey: "metaphor.dance-couples-equilibrium.breaks.bound-1.card",
    },
    {
      id: "bound-2",
      text: "Only temperature changes K.",
      cardKey: "metaphor.dance-couples-equilibrium.breaks.bound-2.card",
    },
    {
      id: "bound-3",
      text: "Rates depend on collisions and energy.",
      cardKey: "metaphor.dance-couples-equilibrium.breaks.bound-3.card",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "exchange", shows: "exchange", sets: ["A", "B", "K"], seconds: 3 }],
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
  ...compose((_state, _a, u) => {
    const x = 0.32 + 0.32 * Math.cos(3 * pi * u);
    return [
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
