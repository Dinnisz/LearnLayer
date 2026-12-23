import { ramp, pulse, mix } from "../../motion";
// Morin, Open Data Structures / OpenStax Introduction to Computer Science
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq, pi } from "../../sceneKit";
import { binarySearchTrace } from "../../../illustrations/animated/algorithms";
export default spec({
  id: "phone-book-binary",
  version: 1,
  tier: "E",

  areas: ["other", "computing"],
  concepts: ["phone-book-binary"],
  triggers: {
    pt: ["pesquisa binária", "busca binária", "lista ordenada", "pesquisa dicotómica", "busca dicotómica"],
    en: ["binary search", "sorted list"],
  },
  antiTriggers: { pt: ["ordenação"], en: ["sorting"] },
  holds: ["Binary search"],
  neverFor: ["sorting"],
  parts: [
    { id: "page", standsFor: "Middle index" },
    { id: "book", standsFor: "Interval" },
  ],
  mapping: [
    {
      part: "page",
      param: null,
    },
    {
      part: "book",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Requires ordered random access.",
    },
    {
      id: "bound-2",
      text: "Duplicates need not yield the first index.",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "search", shows: "search", sets: ["items", "target"], seconds: 3 }],
  params: {
    items: param("count", "", "items", 7, 1, 8, false),
    target: param("count", "", "target", 12, 0, 1e30, false),
    index: param("dimensionless", "", "index", -1, -1, 1e30, true),
  },
  calculate: (v, _mode) => ({ index: binarySearchTrace([1, 3, 5, 7, 9, 12, 16], v.target).found ?? -1 }),
  ...compose((state, _a, u) => {
    const v = state.values;
    const values = state.items?.map(Number) ?? [1, 3, 5, 7, 9, 12, 16],
      steps = binarySearchTrace(values, v.target).steps,
      cursor = u * steps.length,
      index = Math.min(steps.length - 1, Math.floor(cursor)),
      step = steps[index],
      prior = steps[Math.max(0, index - 1)],
      progress = ramp(cursor - index, 0, 0.62),
      exclusion = (i: number) =>
        mix(Number(i < prior.low || i > prior.high), Number(i < step.low || i > step.high), progress);
    return [
      ...seq(values.length, (i) =>
        p(
          "book." + i,
          "block",
          (i - 3) * 0.65,
          -0.91 * exclusion(i),
          0,
          [0.44, 1, 0.95],
          (i < step.middle ? -1 : 1) * 0.52 * pulse(u, 0, 0.28),
          1 - 0.85 * exclusion(i) * (1 - ramp(u, 0.9, 1)),
          { label: state.items?.[i] },
        ),
      ),
      p("page", "arrow", (mix(prior.middle, step.middle, progress) - 3) * 0.65, 1.21, 0, 0.52, -pi / 2),
    ];
  }),
});
