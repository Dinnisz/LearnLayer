import { ramp, stepTime } from "../../motion";
// Morin, Open Data Structures / OpenStax Introduction to Computer Science
import { spec, param } from "../../spec";
import { compose, place as p } from "../../composition";
import { pi } from "../../sceneKit";
import { graphRun } from "../../../illustrations/animated/structures";
export const path = (cost: number) =>
  graphRun(
    {
      names: ["A", "B", "C", "D"],
      directed: false,
      edges: [
        { from: 0, to: 1, weight: cost },
        { from: 1, to: 2, weight: 1 },
        { from: 0, to: 3, weight: 4 },
        { from: 3, to: 2, weight: 3 },
      ],
    },
    "dijkstra",
    0,
  )!;
export default spec({
  id: "road-map-graph",
  version: 1,
  tier: "E",

  areas: ["other", "computing"],
  concepts: ["road-map-graph"],
  triggers: {
    pt: [
      "dijkstra",
      "caminho mais curto",
      "percurso em profundidade",
      "grafo ponderado",
      "algoritmo de dijkstra",
      "menor caminho",
      "caminho mínimo",
      "arestas",
    ],
    en: ["dijkstra", "shortest path", "depth first search", "weighted graph", "edges"],
  },
  antiTriggers: { pt: ["árvore de pesquisa", "pesos negativos"], en: ["search tree", "negative weights"] },
  holds: ["Shortest paths"],
  neverFor: ["search tree,negative weights"],
  parts: [
    { id: "marker", standsFor: "Vertex" },
    { id: "roads", standsFor: "Edges" },
  ],
  mapping: [
    {
      part: "marker",
      param: null,
    },
    {
      part: "roads",
      param: null,
    },
  ],
  breaks: [
    {
      id: "bound-1",
      text: "Dijkstra requires nonnegative weights.",
    },
    {
      id: "bound-2",
      text: "Real routing also considers traffic.",
    },
  ],
  variants: ["standard"],
  actions: [{ id: "route", shows: "route", sets: ["cost"], seconds: 3 }],
  params: {
    cost: param("dimensionless", "", "cost", 2, 1, 1e30, false),
    distance: param("dimensionless", "", "distance", 0, 0, 1e30, true),
  },
  calculate: (v, _mode) => ({ distance: path(v.cost).distances[2] }),
  ...compose((state, _a, u) => {
    const t = pi * stepTime(u, 2),
      side = state.values.cost + 1 <= 7 ? 1 : -1;
    return [
      p("roads", "graph", 0, 0, 0, 2.04),
      p("roads.cueRoute", "angle", 0, 0, 0.12, 1, 0, ramp(u, 0, 0.09) * (1 - ramp(u, 0.93, 1)), {
        focused: true,
        draw: t / pi,
        path: [
          [1.67, 0, 0],
          [0, side * 1.35, 0],
          [-1.67, 0, 0],
        ],
      }),
      p("marker", "anchor", 1.67 * Math.cos(t), (u === 1 ? 1 : side) * 1.35 * Math.sin(t), 0.27, 0.64),
    ];
  }),
});
