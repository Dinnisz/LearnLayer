import { stagger, ramp, spring } from "../../motion";
// OpenStax Principles of Economics 3e
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "market-stalls",
  version: 1,
  tier: "Q",

  areas: ["other", "economics"],
  concepts: ["market-stalls"],
  triggers: {
    pt: [
      "quantidade de equilíbrio",
      "oferta e procura",
      "preço de equilíbrio",
      "procura e oferta",
      "equilíbrio de mercado",
      "curva da procura",
      "curva da oferta",
      "preço e a quantidade de equilíbrio",
      "excesso de procura",
    ],
    en: ["supply and demand", "equilibrium price", "market equilibrium"],
  },
  antiTriggers: { pt: ["macroeconomia"], en: ["macroeconomics"] },
  holds: ["Linear supply and demand"],
  neverFor: ["macroeconomics"],
  parts: [
    { id: "stall", standsFor: "Equilibrium price" },
    { id: "buyers", standsFor: "Quantity" },
  ],
  mapping: [
    {
      part: "stall",
      param: "price",
    },
    {
      part: "buyers",
      param: "quantity",
    },
  ],
  breaks: [
    { id: "bound-1", text: "Other conditions held fixed." },
    {
      id: "bound-2",
      text: "Power and imperfect information affect markets.",
    },
  ],
  variants: ["standard"],
  actions: [
    { id: "adjust", shows: "adjust", sets: ["a", "b", "c", "d"], seconds: 3 },
    {
      id: "demand",
      shows: "more buyers want it (demand up 25 %): the price and the quantity sold both rise",
      sets: [],
      seconds: 3.5,
    },
  ],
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
  ...compose((state, action, raw) => {
    const v = state.values;
    // demand: a grows by a quarter, so the price moves to (1.25 a − c) / (b + d) and two more buyers join the queue.
    const demand = action === "demand",
      u = demand ? 1 : raw,
      shift = demand ? ramp(raw, 0.3, 0.9) : 0,
      raised = (1.25 * v.a - v.c) / (v.b + v.d),
      shown = v.price + (raised - v.price) * shift;
    return [
      ...seq(2, (i) =>
        p(
          "buyers.cueNew" + i,
          "person",
          -1.79 + (i + 1.5) * 0.86,
          -0.08,
          2.3 - 0.5 * ramp(raw, 0.05 + 0.1 * i, 0.45 + 0.1 * i),
          0.84,
          0,
          demand ? ramp(raw, 0.05 + 0.1 * i, 0.15 + 0.1 * i) : 0,
          { pose: "walk" },
        ),
      ),
      ...seq(2, (i) => p("stall." + i, "counter", i ? 1.24 : -1.24, -0.36, -0.61, 1.13)),
      ...seq(5, (i) =>
        p(
          "buyers." + i,
          "person",
          i * 0.86 - 1.79,
          -0.08,
          1.94 - stagger(i, 5, ramp(u, 0.12, 1), 0.38) * 1.42,
          0.84,
          0,
          true,
          { pose: "walk" },
        ),
      ),
      ...seq(5, (i) =>
        p("stall.cue" + i, "block", -0.6 - i * 0.35, 0.27, -0.32, 0.19, 0, 1 - stagger(i, 5, ramp(u, 0.14, 1), 0.38)),
      ),
      p("stall.sign", "card", 1.36, 0.24 + spring(u) * 0.71 + 0.3 * shift, -0.63, 0.65, 0, 1, {
        label: demand
          ? raw < 1
            ? shown.toFixed(2) + (!state.readouts.price || state.readouts.price.includes("€") ? " €" : "")
            : undefined
          : u < 1
            ? state.readouts.price
            : undefined,
      }),
    ];
  }),
});
