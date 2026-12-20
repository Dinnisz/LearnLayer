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
  source: "OpenStax Calculus 1–3",
  titleKey: "metaphor.bread-slices-volume.title",
  areas: ["math", "calculus"],
  concepts: ["bread-slices-volume"],
  triggers: {
    pt: ["soma de riemann", "volume por secções", "cavalieri", "volume de revolução"],
    en: ["riemann sum", "volume by slicing", "cavalieri", "solid of revolution"],
  },
  antiTriggers: { pt: ["impróprio"], en: ["improper"] },
  holds: ["Volume by slicing"],
  neverFor: ["improper"],
  parts: [
    { id: "slice", labelKey: "metaphor.bread-slices-volume.slice.thing", standsFor: "Slices" },
    { id: "loaf", labelKey: "metaphor.bread-slices-volume.loaf.thing", standsFor: "Volume" },
    { id: "board", labelKey: "metaphor.bread-slices-volume.board.thing", standsFor: "Sum" },
  ],
  mapping: [
    {
      thingKey: "metaphor.bread-slices-volume.slice.thing",
      conceptKey: "metaphor.bread-slices-volume.slice.concept",
      param: "n",
    },
    {
      thingKey: "metaphor.bread-slices-volume.loaf.thing",
      conceptKey: "metaphor.bread-slices-volume.loaf.concept",
      param: "volume",
    },
    {
      thingKey: "metaphor.bread-slices-volume.board.thing",
      conceptKey: "metaphor.bread-slices-volume.board.concept",
      param: "sum",
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Exact only as slice thickness tends to zero.",
      cardKey: "metaphor.bread-slices-volume.breaks.bound-1.card",
    },
    {
      id: "bound-2",
      text: "Slices must be perpendicular to the axis.",
      cardKey: "metaphor.bread-slices-volume.breaks.bound-2.card",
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
