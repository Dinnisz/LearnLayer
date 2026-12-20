import { ramp } from "../../motion";
// OpenStax Principles of Economics 3e
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";

export default spec({
  id: "one-oven-bakery",
  version: 1,
  tier: "Q",
  source: "OpenStax Principles of Economics 3e",
  titleKey: "metaphor.one-oven-bakery.title",
  areas: ["other", "economics"],
  concepts: ["one-oven-bakery"],
  triggers: {
    pt: ["custo de oportunidade", "fronteira de possibilidades de produção"],
    en: ["opportunity cost", "production possibility frontier"],
  },
  antiTriggers: { pt: ["comércio internacional"], en: ["international trade"] },
  holds: ["Opportunity cost"],
  neverFor: ["international trade"],
  parts: [
    { id: "oven", labelKey: "metaphor.one-oven-bakery.oven.thing", standsFor: "Resource" },
    { id: "loaf", labelKey: "metaphor.one-oven-bakery.loaf.thing", standsFor: "Maximum output" },
    { id: "cake", labelKey: "metaphor.one-oven-bakery.cake.thing", standsFor: "Opportunity cost" },
  ],
  mapping: [
    {
      thingKey: "metaphor.one-oven-bakery.oven.thing",
      conceptKey: "metaphor.one-oven-bakery.oven.concept",
      param: null,
    },
    {
      thingKey: "metaphor.one-oven-bakery.loaf.thing",
      conceptKey: "metaphor.one-oven-bakery.loaf.concept",
      param: "bread",
    },
    {
      thingKey: "metaphor.one-oven-bakery.cake.thing",
      conceptKey: "metaphor.one-oven-bakery.cake.concept",
      param: "cost",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Reallocation is rarely costless.",
      cardKey: "metaphor.one-oven-bakery.breaks.bound-1.card",
    },
    { id: "bound-2", text: "Technology shifts the frontier.", cardKey: "metaphor.one-oven-bakery.breaks.bound-2.card" },
  ],
  variants: ["standard"],
  actions: [{ id: "choose", shows: "choose", sets: ["bread", "cake"], seconds: 3 }],
  params: {
    bread: param("dimensionless", "", "bread", 12, 1, 1e30, false),
    cake: param("dimensionless", "", "cake", 4, 1, 1e30, false),
    cost: param("dimensionless", "", "cost", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ cost: v.bread / v.cake }),
  ...compose((_state, _a, u) => {
    return [
      p("oven", "block", 0, 0, -0.76, [1.78, 1.91, 1.37]),
      p("oven.door", "block", 0, -0.16, 0.09, [1.31, 1.12, 0.08], 0, true, { look: "shade" }),
      // The one resource is the heat: a single blue element, so the oven itself stays white.
      p("oven.heat", "block", 0, 0.33, 0.15, [1.05, 0.07, 0.06], 0, true, { look: "accent" }),
      p("loaf", "sphere", -1.86 + 1.38 * (1 - ramp(u, 0, 0.67)), -0.46, 0.61, [0.82, 0.48, 0.53]),
      p("cake", "disc", 2 - 2 * ramp(u, 0.25, 1), -0.37, 0.37, [0.79, 2, 0.81]),
    ];
  }),
});
