import { pulse } from "../../motion";
// OpenStax Principles of Economics 3e
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";

export default spec({
  id: "circular-flow-pipes",
  version: 1,
  tier: "I",

  areas: ["other", "economics"],
  concepts: ["circular-flow-pipes"],
  triggers: {
    pt: [
      "fluxo circular do rendimento",
      "circuito económico",
      "óticas do pib",
      "fluxos reais",
      "fluxos monetários",
      "famílias e empresas",
      "agentes económicos",
    ],
    en: ["circular flow of income", "economic circuit", "circular flow", "households and firms", "real flows"],
  },
  antiTriggers: { pt: ["multiplicador"], en: ["multiplier"] },
  holds: ["Circular flow of income"],
  neverFor: ["multiplier"],
  parts: [
    { id: "firm", standsFor: "Firms" },
    { id: "home", standsFor: "Households" },
    { id: "flow", standsFor: "Income" },
  ],
  mapping: [
    {
      part: "firm",
      param: null,
    },
    {
      part: "home",
      param: null,
    },
    {
      part: "flow",
      param: null,
    },
  ],
  breaks: [
    { id: "bound-1", text: "Economies are not machines." },
    { id: "bound-2", text: "Credit can create money." },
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
