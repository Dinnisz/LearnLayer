import { stagger, ramp, easeInOut } from "../../motion";
// OpenStax Precalculus 2e, Introductory Statistics
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";
import { parseExpression, evaluate } from "../../../math/expression";
export default spec({
  id: "balance-scale",
  version: 1,
  tier: "Q",
  source: "OpenStax Precalculus 2e, Introductory Statistics",
  titleKey: "metaphor.balance-scale.title",
  areas: ["math"],
  concepts: ["balance-scale"],
  triggers: {
    pt: ["equação do primeiro grau", "equação linear", "isolar a incógnita", "inequação linear"],
    en: ["linear equation", "linear inequality"],
  },
  antiTriggers: { pt: ["segundo grau", "módulo", "exponencial"], en: ["quadratic", "absolute value", "exponential"] },
  holds: ["Linear equations"],
  neverFor: ["quadratic,absolute value,exponential"],
  parts: [
    { id: "bag", labelKey: "metaphor.balance-scale.bag.thing", standsFor: "Unknown" },
    { id: "scale", labelKey: "metaphor.balance-scale.scale.thing", standsFor: "Equality" },
    { id: "weights", labelKey: "metaphor.balance-scale.weights.thing", standsFor: "Right side" },
  ],
  mapping: [
    { thingKey: "metaphor.balance-scale.bag.thing", conceptKey: "metaphor.balance-scale.bag.concept", param: "x" },
    { thingKey: "metaphor.balance-scale.scale.thing", conceptKey: "metaphor.balance-scale.scale.concept", param: null },
    {
      thingKey: "metaphor.balance-scale.weights.thing",
      conceptKey: "metaphor.balance-scale.weights.concept",
      param: "right",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "No negative weights or sign reversal.",
      cardKey: "metaphor.balance-scale.breaks.bound-1.card",
    },
    { id: "bound-2", text: "Division by zero is undefined.", cardKey: "metaphor.balance-scale.breaks.bound-2.card" },
    { id: "bound-3", text: "Only linear equations.", cardKey: "metaphor.balance-scale.breaks.bound-3.card" },
  ],
  variants: ["standard"],
  actions: [
    { id: "balance", shows: "balance", sets: ["a", "b", "c", "d"], seconds: 3 },
    // The step that teaches: the same weight taken off both pans, and the beam stays level.
    { id: "subtract", shows: "remove the same from both sides", sets: [], seconds: 3, phases: [0, 0.2, 0.62, 1] },
  ],
  params: {
    a: param("dimensionless", "", "a", 2, -1e8, 1e30, false),
    b: param("dimensionless", "", "b", 1, -1e8, 1e30, false),
    c: param("dimensionless", "", "c", 1, -1e8, 1e30, false),
    d: param("dimensionless", "", "d", 3, -1e8, 1e30, false),
    x: param("dimensionless", "", "x", -1e20, -1e20, 1e30, true),
    left: param("dimensionless", "", "left", -1e30, -1e30, 1e30, true),
    right: param("dimensionless", "", "right", -1e30, -1e30, 1e30, true),
  },
  calculate: (v, _mode) => {
    const x = (v.d - v.b) / (v.a - v.c);
    return {
      x,
      left: evaluate(parseExpression("a*x+b"), { a: v.a, x, b: v.b }),
      right: evaluate(parseExpression("c*x+d"), { c: v.c, x, d: v.d }),
    };
  },
  ...compose((_state, action, u) => {
    const taking = action === "subtract";
    const sway = taking ? 0 : 0.19 * Math.sin(5 * Math.PI * u) * (1 - ramp(u, 0.18, 0.72));
    // subtract: one weight under the bag and one on top of the stack, both taken away together.
    const shown = taking ? ramp(u, 0, 0.12) : 0;
    const off = taking ? easeInOut(ramp(u, 0.2, 0.62)) : 0;
    const lift = taking ? 0.13 * shown * (1 - off) : 0;
    return [
      p("scale", "scale", 0, -0.22, 0, 1.66, sway),
      // Large enough to read as the unknown, with its blue tie; its bottom still rests where it did on the pan.
      p("bag", "bag", -1.42, 0.39 + lift - sway * 1.42, 0, 0.98),
      p(
        "weights.cueLeft",
        "disc",
        -1.42,
        -0.33 + 0.05 * off,
        1.1 * off,
        0.49,
        0,
        taking ? shown * (1 - ramp(u, 0.45, 0.66)) : 0,
      ),
      ...seq(2, (i) =>
        p(
          "weights.cue" + i,
          "disc",
          i ? 1.43 : -1.42,
          0.51 + 0.65 * ramp(u, 0.69, 1),
          0,
          0.41,
          0,
          1 - ramp(u, 0.71, 0.99),
        ),
      ),
      ...seq(3, (i) =>
        p(
          "weights." + i,
          "disc",
          1.43,
          -0.23 +
            0.14 * i +
            sway * 1.43 +
            (taking ? (i === 2 ? 0.75 * off : 0) : (1 - stagger(i, 3, u, 0.4)) * i * 0.69),
          0,
          0.49,
          0,
          taking && i === 2 ? 1 - ramp(u, 0.45, 0.66) : true,
        ),
      ),
    ];
  }),
});
