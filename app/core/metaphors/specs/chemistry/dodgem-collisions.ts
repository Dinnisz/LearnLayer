// OpenStax Chemistry 2e §12
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";

export default spec({
  id: "dodgem-collisions",
  version: 1,
  tier: "I",
  source: "OpenStax Chemistry 2e §12",
  titleKey: "metaphor.dodgem-collisions.title",
  areas: ["physicsChemistry", "chemistry"],
  concepts: ["dodgem-collisions"],
  triggers: {
    pt: ["teoria das colisões", "colisões eficazes", "superfície de contacto"],
    en: ["collision theory", "effective collisions"],
  },
  antiTriggers: { pt: ["lei de velocidade"], en: ["rate law"] },
  holds: ["Collision theory"],
  neverFor: ["rate law"],
  parts: [
    { id: "cart", labelKey: "metaphor.dodgem-collisions.cart.thing", standsFor: "Reactants" },
    { id: "arena", labelKey: "metaphor.dodgem-collisions.arena.thing", standsFor: "Medium" },
  ],
  mapping: [
    {
      thingKey: "metaphor.dodgem-collisions.cart.thing",
      conceptKey: "metaphor.dodgem-collisions.cart.concept",
      param: null,
    },
    {
      thingKey: "metaphor.dodgem-collisions.arena.thing",
      conceptKey: "metaphor.dodgem-collisions.arena.concept",
      param: null,
    },
  ],
  breaks: [
    { id: "bound-1", text: "Molecules have no drivers.", cardKey: "metaphor.dodgem-collisions.breaks.bound-1.card" },
    {
      id: "bound-2",
      text: "Only some collisions reach activation energy.",
      cardKey: "metaphor.dodgem-collisions.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "collide", shows: "collide", sets: [], seconds: 3 }],
  params: {},
  calculate: (_v, _mode) => ({}),
  ...compose((_state, _a, u) => {
    return [
      ...seq(2, (i) => p("cart." + i, "cart", (i ? 1 : -1) * (2.08 - u * 1.24), 0, 0, 0.87, [0, i * pi, 0])),
      p("arena", "block", 0, -0.57, 0, [4.44, 0.15, 1.93]),
    ];
  }),
});
