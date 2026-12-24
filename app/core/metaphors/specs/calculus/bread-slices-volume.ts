import { stagger, pulse, stepTime } from "../../motion";
// OpenStax Calculus 1–3
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";
import { PlottedFunction } from "../../../illustrations/animated/figureCanvas";
import { integral, riemannSum } from "../../../illustrations/animated/calculus";
export default spec({
  id: "bread-slices-volume",
  version: 1,
  tier: "Q",

  areas: ["math", "calculus"],
  concepts: ["bread-slices-volume"],
  triggers: {
    pt: [
      "soma de riemann",
      "volume por secções",
      "cavalieri",
      "volume de revolução",
      "somas de riemann",
      "pontos médios",
      "volume do sólido",
      "sólido de revolução",
      "subintervalos",
    ],
    en: [
      "riemann sum",
      "volume by slicing",
      "cavalieri",
      "solid of revolution",
      "volume of revolution",
      "disc method",
      "washer method",
      "riemann",
      "midpoints",
      "subintervals",
    ],
  },
  antiTriggers: { pt: ["impróprio"], en: ["improper"] },
  holds: ["Volume by slicing"],
  neverFor: ["improper"],
  parts: [
    { id: "slice", standsFor: "Slices" },
    { id: "loaf", standsFor: "Volume" },
    { id: "board", standsFor: "Sum" },
  ],
  mapping: [
    {
      part: "slice",
      param: "n",
    },
    {
      part: "loaf",
      param: "volume",
    },
    {
      part: "board",
      param: "sum",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Exact only as slice thickness tends to zero.",
    },
    {
      id: "bound-2",
      text: "Slices must be perpendicular to the axis.",
    },
  ],
  variants: ["loaf"],
  actions: [{ id: "slice", shows: "slice", sets: ["a", "b", "n"], seconds: 3 }],
  params: {
    a: param("length", "m", "a", 0, 0, 1e30, false),
    b: param("length", "m", "b", 1, 0, 1e30, false),
    n: param("count", "", "n", 100, 2, 500, false),
    volume: param("volume", "m³", "V", 0, 0, 1e30, true),
    sum: param("volume", "m³", "S", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => {
    const f = PlottedFunction.make("1+x-x^2")!;
    return { volume: integral(f, v.a, v.b) ?? NaN, sum: riemannSum(f, v.a, v.b, v.n, "midpoint") ?? NaN };
  },
  ...compose((state, _a, u) => {
    return [
      p("board", "block", 0, -0.96, 0, [4.24, 0.11, 2], 0, 1, {
        label: u < 1 ? (state.values.sum * stepTime(u, 12)).toFixed(3) + " m³" : undefined,
      }),
      ...seq(12, (i) =>
        p(
          i === 7 ? "slice" : "loaf." + i,
          "disc",
          (i - 5.5) * (0.31 + 0.14 * stagger(i, 12, u, 0.78)),
          (i === 7 ? 0.44 * u : 0) + pulse(stagger(i, 12, u, 0.78)) * 0.55,
          0,
          [1.08 + Math.sin((pi * i) / 11) * 0.19, 1.38, 1.1],
          pi / 2,
        ),
      ),
    ];
  }),
});
