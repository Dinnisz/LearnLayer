import { pulse } from "../../motion";
// OpenStax Principles of Economics 3e
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";

export default spec({
  id: "circular-flow-pipes",
  version: 1,
  tier: "I",
  source: "OpenStax Principles of Economics 3e",
  titleKey: "metaphor.circular-flow-pipes.title",
  areas: ["other", "economics"],
  concepts: ["circular-flow-pipes"],
  triggers: {
    pt: ["fluxo circular do rendimento", "circuito económico", "óticas do pib"],
    en: ["circular flow of income", "economic circuit"],
  },
  antiTriggers: { pt: ["multiplicador"], en: ["multiplier"] },
  holds: ["Circular flow of income"],
  neverFor: ["multiplier"],
  parts: [
    { id: "firm", labelKey: "metaphor.circular-flow-pipes.firm.thing", standsFor: "Firms" },
    { id: "home", labelKey: "metaphor.circular-flow-pipes.home.thing", standsFor: "Households" },
    { id: "flow", labelKey: "metaphor.circular-flow-pipes.flow.thing", standsFor: "Income" },
  ],
  mapping: [
    {
      thingKey: "metaphor.circular-flow-pipes.firm.thing",
      conceptKey: "metaphor.circular-flow-pipes.firm.concept",
      param: null,
    },
    {
      thingKey: "metaphor.circular-flow-pipes.home.thing",
      conceptKey: "metaphor.circular-flow-pipes.home.concept",
      param: null,
    },
    {
      thingKey: "metaphor.circular-flow-pipes.flow.thing",
      conceptKey: "metaphor.circular-flow-pipes.flow.concept",
      param: null,
    },
  ],
  breaks: [
    { id: "bound-1", text: "Economies are not machines.", cardKey: "metaphor.circular-flow-pipes.breaks.bound-1.card" },
    { id: "bound-2", text: "Credit can create money.", cardKey: "metaphor.circular-flow-pipes.breaks.bound-2.card" },
  ],
  variants: ["standard"],
  actions: [{ id: "circulate", shows: "circulate", sets: [], seconds: 3 }],
  params: {},
  calculate: (_v, _mode) => ({}),
  ...compose((_state, _a, u) => {
    return [
      p("firm", "factory", -1.86, 0, 0, 0.86),
      p("home", "room", 1.83, 0, 0, 0.91),
      p("flow", "rim", 0, 0, 0, [1.94, 1.27, 2]),
      ...seq(13, (i) =>
        p(
          "flow." + i,
          "sphere",
          1.94 * Math.cos(2 * pi * (i / 13 + (i % 2 && u < 1 ? -u : u))),
          1.27 * Math.sin(2 * pi * (i / 13 + (i % 2 && u < 1 ? -u : u))),
          (i % 2 ? 0.32 : -0.32) * pulse(u),
          0.12,
          0,
          true,
          { focused: true },
        ),
      ),
    ];
  }),
});
