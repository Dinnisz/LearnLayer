import { stagger, ramp, pulse } from "../../motion";
// Morin, Open Data Structures / OpenStax Introduction to Computer Science
import { spec } from "../../spec";
import { compose, place as p } from "../../composition";
import { seq } from "../../sceneKit";

export default spec({
  id: "recipe-algorithm",
  version: 1,
  tier: "I",

  areas: ["other", "computing"],
  concepts: ["recipe-algorithm"],
  triggers: {
    pt: [
      "algoritmo",
      "pseudocódigo",
      "ciclo while",
      "ciclo for",
      "em pseudocódigo",
      "algoritmos",
      "fluxograma",
      "sequência de instruções",
    ],
    en: ["algorithm", "pseudocode", "while loop", "for loop", "flowchart"],
  },
  antiTriggers: { pt: ["complexidade", "ordenação", "dijkstra"], en: ["complexity", "sorting", "dijkstra"] },
  holds: ["Algorithm steps"],
  neverFor: ["complexity,sorting,dijkstra"],
  parts: [
    { id: "cook", standsFor: "Processor" },
    { id: "steps", standsFor: "Instructions" },
    { id: "dish", standsFor: "Result" },
  ],
  mapping: [
    {
      part: "cook",
      param: null,
    },
    {
      part: "steps",
      param: null,
    },
    {
      part: "dish",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Computers do exactly what is written.",
    },
    {
      id: "bound-2",
      text: "Programs cannot rely on ambiguity.",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "follow", shows: "follow", sets: [], seconds: 3 }],
  params: {},
  calculate: (_v, _mode) => ({}),
  ...compose((_state, _a, u) => {
    return [
      p("cook", "person", 0.08, 0, -0.7, 1.33, 0, true, { pose: "point" }),
      p("dish", "plate", 1.16, -0.19, 0.67, 0.91),
      p("dish.food", "sphere", 1.14, 0.86 - ramp(u, 0.63, 0.94) * 0.94, 0.62, 0.41),
      ...seq(3, (i) =>
        p("steps." + i, "card", -1.27, 0.35 * i, 0.36, 0.53 + 0.14 * pulse(stagger(i, 3, u)), 0, stagger(i, 3, u)),
      ),
      p("dish.table", "table", 0, -1, 0.29, [2.27, 1.45, 1.46]),
    ];
  }),
});
