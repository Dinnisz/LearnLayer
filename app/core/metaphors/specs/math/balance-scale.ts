import { stagger, ramp, easeInOut, pulse } from "../../motion";
// OpenStax Precalculus 2e, Introductory Statistics
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";
import { parseExpression, evaluate } from "../../../math/expression";
// «2x + 1», «x − 3», «−x»: one side of a x + b, written the way a student would.
function side(a: number, b: number) {
  const x = a === 1 ? "x" : a === -1 ? "−x" : a === 0 ? "" : String(a).replace("-", "−") + "x";
  if (!x) return String(b).replace("-", "−");
  return b === 0 ? x : x + (b < 0 ? " − " : " + ") + String(Math.abs(b));
}
export default spec({
  id: "balance-scale",
  version: 1,
  tier: "Q",

  areas: ["math"],
  concepts: ["balance-scale"],
  triggers: {
    pt: [
      "equação do primeiro grau",
      "equação linear",
      "isolar a incógnita",
      "inequação linear",
      "resolve a equação",
      "resolva a equação",
      "resolver a equação",
      "equações do 1 grau",
      "equação do 1 grau",
      "solução da equação",
    ],
    en: ["linear equation", "linear inequality", "solve the equation"],
  },
  antiTriggers: { pt: ["segundo grau", "módulo", "exponencial"], en: ["quadratic", "absolute value", "exponential"] },
  holds: ["Linear equations"],
  neverFor: ["quadratic,absolute value,exponential"],
  parts: [
    { id: "bag", standsFor: "Unknown" },
    { id: "scale", standsFor: "Equality" },
    { id: "weights", standsFor: "Right side" },
  ],
  mapping: [
    { part: "bag", param: "x" },
    { part: "scale", param: null },
    {
      part: "weights",
      param: "right",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "No negative weights or sign reversal.",
    },
    { id: "bound-2", text: "Division by zero is undefined." },
    { id: "bound-3", text: "Only linear equations." },
  ],
  variants: ["standard"],
  actions: [
    { id: "balance", shows: "balance", sets: ["a", "b", "c", "d"], seconds: 3 },
    // The step that teaches: the same weight taken off both pans, and the beam stays level.
    { id: "subtract", shows: "remove the same from both sides", sets: [], seconds: 3, phases: [0, 0.2, 0.62, 1] },
    {
      id: "toEquation",
      phases: [0, 0.2, 0.7, 1],
      shows: "the real thing: the balance becomes the equation a x + b = c x + d, each pan one side",
      sets: [],
      seconds: 3,
      bridge: true,
    },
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
  ...compose(
    (state, action, raw) => {
      // toEquation: the settled balance steps back and the equation it stands for appears over the beam.
      const equation = action === "toEquation",
        u = equation ? 1 : raw,
        morph = equation ? ramp(raw, 0.2, 0.7) : 0,
        v = state.values;
      const taking = action === "subtract";
      // The bag's side is heavier until the last weight lands; from then on the beam stays level.
      const sway = taking ? 0 : 0.13 * (1 - ramp(u, 0.02, 0.27));
      // As many weights as x is worth, when it can be counted, and one more that leaves both sides.
      const worth = Number.isInteger(v.x) && v.x! >= 1 && v.x! <= 5 ? v.x! : 2;
      // The bag is lifted a little as it is named.
      const nod = taking || equation ? 0 : 0.12 * pulse(u, 0.45, 0.8);
      // subtract: one weight under the bag and one on top of the stack, both taken away together.
      const shown = taking ? ramp(u, 0, 0.12) : 0;
      const off = taking ? easeInOut(ramp(u, 0.2, 0.62)) : 0;
      const lift = taking ? 0.13 * shown * (1 - off) : 0;
      return [
        p("scale.cueEquation", "sphere", 0, 1.1, 0.4, 0.02, 0, morph, {
          label: side(v.a!, v.b!) + " = " + side(v.c!, v.d!),
        }),
        p("scale", "scale", 0, -0.22, 0, 1.66, sway),
        // Large enough to read as the unknown, with its blue tie; its bottom still rests where it did on the pan.
        p("bag", "bag", -1.42, 0.39 + lift + nod - sway * 1.42, 0, 0.98),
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
        ...seq(worth + 1, (i) =>
          p(
            "weights." + i,
            "disc",
            1.43,
            -0.23 +
              0.14 * i +
              sway * 1.43 +
              (taking ? (i === worth ? 0.75 * off : 0) : (1 - stagger(i, worth + 1, ramp(u, 0, 0.27), 0.4)) * i * 0.5),
            0,
            0.49,
            0,
            i === worth ? (equation ? 0 : taking ? 1 - ramp(u, 0.45, 0.66) : true) : true,
          ),
        ),
      ];
    },
    () => ({ yaw: 0, pitch: 0.27 }),
  ),
});
