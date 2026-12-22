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

  areas: ["other", "computing"],
  concepts: ["train-cars-linked-list"],
  triggers: {
    pt: [
      "lista ligada",
      "lista encadeada",
      "apontador seguinte",
      "listas ligadas",
      "insere um nó",
      "insere o nó",
      "inserir um nó",
    ],
    en: ["linked list", "next pointer"],
  },
  antiTriggers: { pt: ["vetores"], en: ["vectors"] },
  holds: ["Linked list insertion"],
  neverFor: ["vectors"],
  parts: [
    { id: "car", standsFor: "Node" },
    { id: "link", standsFor: "Link" },
  ],
  mapping: [
    {
      part: "car",
      param: null,
    },
    {
      part: "link",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Nodes may be far apart in memory.",
    },
    {
      id: "bound-2",
      text: "No direct access by index.",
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
