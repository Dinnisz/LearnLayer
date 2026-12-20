// OpenStax Principles of Economics 3e
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "market-stalls",
  version: 1,
  tier: "Q",
  source: "OpenStax Principles of Economics 3e",
  titleKey: "metaphor.market-stalls.title",
  areas: ["other", "economics"],
  concepts: ["market-stalls"],
  triggers: {
    pt: ["oferta e procura", "preço de equilíbrio", "procura e oferta"],
    en: ["supply and demand", "equilibrium price"],
  },
  antiTriggers: { pt: ["macroeconomia"], en: ["macroeconomics"] },
  holds: ["Linear supply and demand"],
  neverFor: ["macroeconomics"],
  parts: [
    { id: "stall", labelKey: "metaphor.market-stalls.stall.thing", standsFor: "Equilibrium price" },
    { id: "buyers", labelKey: "metaphor.market-stalls.buyers.thing", standsFor: "Quantity" },
  ],
  mapping: [
    {
      thingKey: "metaphor.market-stalls.stall.thing",
      conceptKey: "metaphor.market-stalls.stall.concept",
      param: "price",
    },
    {
      thingKey: "metaphor.market-stalls.buyers.thing",
      conceptKey: "metaphor.market-stalls.buyers.concept",
      param: "quantity",
    },
  ],
  breaks: [
    { id: "bound-1", text: "Other conditions held fixed.", cardKey: "metaphor.market-stalls.breaks.bound-1.card" },
    {
      id: "bound-2",
      text: "Power and imperfect information affect markets.",
      cardKey: "metaphor.market-stalls.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "adjust", shows: "adjust", sets: ["a", "b", "c", "d"], seconds: 3 }],
  params: {
    a: param("dimensionless", "", "a", 80, 0, 1e30, false),
    b: param("dimensionless", "", "b", 2, 0, 1e30, false),
    c: param("dimensionless", "", "c", 20, -1e5, 1e30, false),
    d: param("dimensionless", "", "d", 1, 0, 1e30, false),
    price: param("dimensionless", "€", "P", 0, 0, 1e30, true),
    quantity: param("dimensionless", "", "Q", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => {
    const price = (v.a - v.c) / (v.b + v.d);
    return { price, quantity: v.c + v.d * price };
  },
  ...compose((_state, _a, u) => {
    return [
      ...seq(2, (i) => p("stall." + i, "counter", i ? 1.24 : -1.24, -0.36, -0.61, 1.13)),
      ...seq(5, (i) =>
        p("buyers." + i, "person", i * 0.86 - 1.79, -0.08, 1.94 - u * 1.42, 0.84, 0, true, { pose: "walk" }),
      ),
      p("stall.sign", "card", 1.36, 0.24 + u * 0.71, -0.63, 0.65),
    ];
  }),
});
