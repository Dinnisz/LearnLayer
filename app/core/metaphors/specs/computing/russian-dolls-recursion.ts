import { stagger, ramp } from "../../motion";
// Morin, Open Data Structures / OpenStax Introduction to Computer Science
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";
import { recursionTrace } from "../../../illustrations/animated/loops";
export default spec({
  id: "russian-dolls-recursion",
  version: 1,
  tier: "E",

  areas: ["other", "computing"],
  concepts: ["russian-dolls-recursion"],
  triggers: {
    pt: [
      "recursão",
      "função recursiva",
      "caso base",
      "fatorial",
      "recursiva",
      "recursivo",
      "recursivas",
      "chamada recursiva",
    ],
    en: ["recursion", "recursive function", "base case", "factorial", "recursive", "recursive call"],
  },
  antiTriggers: { pt: ["iteração simples"], en: ["simple iteration"] },
  holds: ["Recursive calls"],
  neverFor: ["simple iteration"],
  parts: [
    { id: "dolls", standsFor: "Calls" },
    { id: "core", standsFor: "Base case" },
  ],
  mapping: [
    {
      part: "dolls",
      param: null,
    },
    {
      part: "core",
      param: null,
    },
  ],
  breaks: [
    { id: "bound-1", text: "Recursion may branch." },
    {
      id: "bound-2",
      text: "Without a base case calls may never end.",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "unpack", shows: "unpack", sets: ["n"], seconds: 3 }],
  params: {
    n: param("count", "", "n", 4, 1, 6, false),
    result: param("dimensionless", "", "result", 0, 0, 1e30, true),
    depth: param("dimensionless", "", "depth", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => {
    const trace = recursionTrace("factorial", v.n)!;
    return { result: trace.calls[0].result, depth: trace.calls.length };
  },
  ...compose(
    (state, _a, u) => {
      const v = state.values;
      // Side by side without touching, all standing on the same floor: the whole row fits the picture.
      const whole = seq(v.depth, (i) => 1.09 - 0.13 * i),
        row = whole.reduce((sum, s) => sum + 1.36 * s + 0.1, -0.1),
        fit = Math.min(1, 5.5 / row);
      return seq(v.depth, (i) => {
        const s = fit * whole[i]!,
          before = whole.slice(0, i).reduce((sum, w) => sum + 1.36 * w + 0.1, 0),
          x = fit * (before + 0.68 * whole[i]! - row / 2) * ramp(u, 0.04, 0.62),
          y = -1.35 + 0.94 * s;
        return [
          p("dolls." + i, "sphere", x, y, 0, [s, 1.38 * s, s]),
          p(
            i === v.depth - 1 ? "core" : "dolls.head" + i,
            "sphere",
            x,
            y +
              1.01 * s +
              0.57 *
                fit *
                (stagger(i, v.depth, ramp(u, 0, 0.52)) - stagger(v.depth - i - 1, v.depth, ramp(u, 0.52, 1))),
            0,
            0.68 * s,
          ),
        ];
      }).flat();
    },
    () => ({ yaw: -0.15, pitch: 0.27 }),
  ),
});
