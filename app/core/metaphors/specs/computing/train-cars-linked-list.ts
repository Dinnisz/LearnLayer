import { ramp } from "../../motion";
// Morin, Open Data Structures / OpenStax Introduction to Computer Science
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";
import { linkedListAfter } from "../../../illustrations/animated/algorithms";
export default spec({
  id: "train-cars-linked-list",
  version: 1,
  tier: "E",
  source: "Morin, Open Data Structures / OpenStax Introduction to Computer Science",
  titleKey: "metaphor.train-cars-linked-list.title",
  areas: ["other", "computing"],
  concepts: ["train-cars-linked-list"],
  triggers: { pt: ["lista ligada", "lista encadeada", "apontador seguinte"], en: ["linked list", "next pointer"] },
  antiTriggers: { pt: ["vetores"], en: ["vectors"] },
  holds: ["Linked list insertion"],
  neverFor: ["vectors"],
  parts: [
    { id: "car", labelKey: "metaphor.train-cars-linked-list.car.thing", standsFor: "Node" },
    { id: "link", labelKey: "metaphor.train-cars-linked-list.link.thing", standsFor: "Link" },
  ],
  mapping: [
    {
      thingKey: "metaphor.train-cars-linked-list.car.thing",
      conceptKey: "metaphor.train-cars-linked-list.car.concept",
      param: null,
    },
    {
      thingKey: "metaphor.train-cars-linked-list.link.thing",
      conceptKey: "metaphor.train-cars-linked-list.link.concept",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Nodes may be far apart in memory.",
      cardKey: "metaphor.train-cars-linked-list.breaks.bound-1.card",
    },
    {
      id: "bound-2",
      text: "No direct access by index.",
      cardKey: "metaphor.train-cars-linked-list.breaks.bound-2.card",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "insert", shows: "insert", sets: ["items", "index"], seconds: 3 }],
  params: {
    ops: param("count", "", "ops", 1),
    items: param("count", "", "items", 3, 1, 5, false),
    index: param("count", "", "index", 1, 0, 4, false),
  },
  calculate: (_v, _mode) => ({}),
  ...compose((state, _a, u) => {
    const v = state.values;
    const values = state.items ?? ["A", "B", "C"],
      result = linkedListAfter(values, "insert", v.index, state.ops?.[0] ?? "D") ?? values;
    return [
      ...seq(result.length, (i) =>
        p(
          "car." + i,
          "cart",
          (i - (result.length - 1) / 2) * 1.27,
          i === v.index ? 1.55 * (1 - ramp(u, 0.23, 0.76)) : 0,
          0,
          0.63,
          0,
          true,
          { label: state.items ? result[i] : undefined },
        ),
      ),
      ...seq(result.length - 1, (i) =>
        p(
          "link." + i,
          "arrow",
          (i - (result.length - 2) * 0.5) * 1.27,
          0,
          0,
          0.25,
          0,
          Math.abs(i - v.index + 0.5) < 1 ? 1 - ramp(u, 0.02, 0.22) + ramp(u, 0.73, 0.92) : 1,
        ),
      ),
    ];
  }),
});
